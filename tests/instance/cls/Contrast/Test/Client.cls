/// The client SSL configuration every request to an outside address uses: made in %SYS by the install, a client's,
/// enabled, verifying the server's certificate against the system's certificate bundle; made again when it is missing,
/// and left as it is when it exists. The configurations the image comes with are never used: none of them verifies.
/// The product's own API, when its address is https, is reached over it too, also from a request to Contrast's API,
/// which may not read %SYS and goes by the verdict the install keeps.
Class Contrast.Test.Client Extends %UnitTest.TestCase
{

/// The temporary global of the test's own TLS server.
Parameter SERVED = "^IRIS.Temp.ContrastTestClient";

/// The configuration as the install made it, read back in %SYS.
Method TestConfiguration()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL
	Do $$$AssertEquals(name, "Contrast.Client.SSL", "the configuration's name")
	If '$$$AssertTrue(..Read(name, .props), "it exists in %SYS") Quit
	Do $$$AssertEquals(props("Type"), 0, "a client's")
	Do $$$AssertEquals(props("Enabled"), 1, "enabled")
	Do $$$AssertEquals(props("VerifyPeer"), 1, "it verifies the server's certificate")
	Do $$$AssertEquals(props("CAFile"), "/etc/ssl/certs/ca-certificates.crt", "against the system's bundle")
	Do $$$AssertEquals(props("CAFile"), ##class(Contrast.Setup).#CAFILE, "the file the install names")
	Do $$$AssertTrue(##class(%File).GetFileSize(props("CAFile")) > 0, "the bundle is in the image")
	Do $$$AssertTrue(##class(Contrast.Weather.Live).Tls(name, .why), "the weather service's check passes: "_why)
}

/// A second install changes nothing: the configuration's every property reads back the same.
Method TestRepeat()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL
	If '$$$AssertTrue(..Read(name, .before), "it exists before") Quit
	Do $$$AssertStatusOK(##class(Contrast.Setup).ClientSSL(), "the install's step runs again")
	Do $$$AssertEquals(..InSys(), 0, "and writes nothing of Contrast's in %SYS")
	Do $$$AssertTrue(..Read(name, .after), "it still exists")
	Do $$$AssertEquals(..Differences(.before, .after), "", "no property changed")
}

/// One that exists is left as it is, even when someone changed it; the weather service's check then refuses it.
Method TestExistingKept()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL
	If '$$$AssertTrue(..Read(name, .kept), "it exists before") Quit
	Try {
		Do $$$AssertStatusOK(..Modify(name, "VerifyPeer", 0), "changed to verify nothing")
		Do $$$AssertStatusOK(##class(Contrast.Setup).ClientSSL(), "the install's step runs again")
		Do ..Read(name, .props)
		Do $$$AssertEquals(props("VerifyPeer"), 0, "the change is kept")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Tls(name, .why), "and the weather service refuses it")
		Do $$$AssertEquals(why, "the SSL configuration "_name_" does not verify the server's certificate", "with its reason")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do $$$AssertStatusOK(..Modify(name, "VerifyPeer", kept("VerifyPeer")), "put back")
	Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(), "and kept as verifying again")
}

/// A configuration that is missing is made with the four properties.
Method TestMadeWhenMissing()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL
	If '$$$AssertTrue(..Read(name, .kept), "it exists before") Quit
	Try {
		Do $$$AssertStatusOK(..Drop(name), "removed")
		Do $$$AssertNotTrue(..Read(name), "it is gone")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Tls(name, .why), "the weather service refuses a missing one")
		Do $$$AssertEquals(why, "the SSL configuration "_name_" does not exist", "with its reason")
		Kill ^Contrast.Config("clientSSL")
		Do $$$AssertStatusOK(##class(Contrast.Setup).ClientSSL(), "the install's step makes it")
		Do $$$AssertEquals(..Verdict(), name_" 1 "_##class(Contrast.Setup).#CAFILE_" ", "and keeps the verdict on it in this namespace")
		Do $$$AssertEquals(..InSys(), 0, "and writes nothing of Contrast's in %SYS")
		If $$$AssertTrue(..Read(name, .props), "it exists again") {
			Do $$$AssertEquals(props("Type")_" "_props("Enabled")_" "_props("VerifyPeer")_" "_props("CAFile"), "0 1 1 /etc/ssl/certs/ca-certificates.crt", "client, enabled, verifying, the system's bundle")
			Do $$$AssertEquals(..Differences(.kept, .props), "", "as the first start made it")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	// Whatever the assertions said, the configuration ends as it began, so a fault here cannot fail a later class.
	Do $$$AssertStatusOK(..Restore(name, .kept), "put back as it was")
	Do $$$AssertTrue(..Read(name, .props) && (..Differences(.kept, .props) = ""), "it exists at the end as it began")
	Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(), "and is kept as verifying")
}

/// Puts configuration <var>name</var> back to the properties <var>kept</var>, making it again when it is missing.
ClassMethod Restore(name As %String, ByRef kept) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	If ##class(Security.SSLConfigs).Exists(name) Quit ##class(Security.SSLConfigs).Modify(name, .kept)
	Quit ##class(Security.SSLConfigs).Create(name, .kept)
}

/// Every configuration the image comes with accepts any certificate, so the weather service's check refuses each.
Method TestImageConfigurationsRefused()
{
	Set names = ..Names(), ours = ##class(Contrast.Setup).#CLIENTSSL, seen = 0
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i)
		Continue:name=ours
		Do ..Read(name, .props)
		Continue:props("Type")'=0
		Set seen = seen + 1
		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Tls(name, .why), name_" is refused: "_why)
	}
	Do $$$AssertTrue(seen > 0, "the image's client configurations were read: "_seen)
	Do $$$AssertTrue($ListFind(names, "ISC.FeatureTracker.SSL.Config"), "ISC.FeatureTracker.SSL.Config among them")
}

/// The four clients of the product's API (issues, KPIs, attributes, inventory) reach an https address over this
/// configuration, checking the server's name against its certificate, and never over a configuration of the image; an
/// http address stays plain; while the configuration cannot verify a server, none of them makes a request.
Method TestProductClientsHttps()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL, setting = "CONTRAST_PRODUCT_API_BASE"
	Set had = ($Data(^Contrast.Config("setting", setting), was) # 2)
	If '$$$AssertTrue(..Read(name, .kept), "the configuration exists before") Quit
	Try {
		Set ^Contrast.Config("setting", setting) = "https://sco.example.com/api/SC/"
		For client = "Issues", "Kpi", "Attributes", "Inventory" {
			Set target = ..ProductTarget(client, .why)
			If '$$$AssertTrue($IsObject(target), client_": a request is made for an https address ("_why_")") Continue
			Do $$$AssertEquals(target.https, 1, client_": over a secure connection")
			Do $$$AssertEquals(target.sslConfiguration, name, client_": with the install's client configuration")
			Do $$$AssertEquals(target.checkServerIdentity, 1, client_": checking the server's name")
			Do $$$AssertEquals(target.server_" "_target.port_" "_target.path, "sco.example.com 443 /api/SC", client_": to the address's host, port 443 and path")
			Do $$$AssertEquals(..Keys(target), "server,port,path,sslConfiguration,https,checkServerIdentity,timeout", client_": and nothing of the credential")
		}
		Set ^Contrast.Config("setting", setting) = "http://gateway:52773/api/SC"
		For client = "Issues", "Kpi", "Attributes", "Inventory" {
			Set target = ..ProductTarget(client, .why)
			If '$$$AssertTrue($IsObject(target), client_": a request is made for an http address ("_why_")") Continue
			Do $$$AssertEquals(target.https_" "_target.sslConfiguration, "0 ", client_": an http address stays plain")
			Do $$$AssertEquals(target.server_" "_target.port, "gateway 52773", client_": to the address's host and port")
		}
		Do $$$AssertEquals(##class(Contrast.Product.Issues).Target(.why, 5).timeout_" "_##class(Contrast.Product.Issues).Target(.why).timeout, "5 15", "an issue call waits its caller's bound, else 15 s")
		Set ^Contrast.Config("setting", setting) = "https://sco.example.com/api/SC"
		Do $$$AssertStatusOK(..Modify(name, "VerifyPeer", 0), "the configuration changed to verify nothing")
		Set reason = "the SSL configuration "_name_" does not verify the server's certificate"
		For client = "Issues", "Kpi", "Attributes", "Inventory" {
			Set target = ..ProductTarget(client, .why)
			Do $$$AssertNotTrue($IsObject(target), client_": then no request is made")
			Do $$$AssertEquals(why, $Select(client = "Attributes": "", 1: "no call made: ")_reason, client_": and it says why")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do $$$AssertStatusOK(..Modify(name, "VerifyPeer", kept("VerifyPeer")), "the configuration put back")
	Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(), "and kept as verifying again")
	If had {
		Set ^Contrast.Config("setting", setting) = was
	} Else {
		Kill ^Contrast.Config("setting", setting)
	}
}

/// The verdict on the install's configuration is kept where Contrast's API role can read it, and follows the
/// configuration: kept as verifying, with its certificate file, while it verifies; as not verifying, with the reason,
/// once a check that reads %SYS finds it does not; as verifying again at the next such check once it is put right. A
/// process that may not read %SYS goes by it (<method>Contrast.Weather.Live.Kept</method>), and refuses a configuration
/// that is not the install's, a verdict that names a certificate file it cannot read, and a missing verdict. Checks of
/// other configurations keep nothing.
Method TestKeptVerdict()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL, file = ##class(Contrast.Setup).#CAFILE
	If '$$$AssertTrue(..Read(name, .kept), "the configuration exists before") Quit
	Try {
		Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(.why), "it verifies: "_why)
		Do $$$AssertEquals(..Verdict(), name_" 1 "_file_" ", "kept as verifying, with its certificate file")
		Do $$$AssertTrue($Get(^Contrast.Config("clientSSL", "at")) ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N.E, "with the time it was kept: "_$Get(^Contrast.Config("clientSSL", "at")))
		Do $$$AssertTrue(##class(Contrast.Weather.Live).Kept(name, .why), "a process that may not read %SYS goes by it: "_why)

		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Tls("ISC.FeatureTracker.SSL.Config"), "a configuration of the image is refused")
		Do $$$AssertEquals(..Verdict(), name_" 1 "_file_" ", "and its check keeps nothing")

		Do $$$AssertStatusOK(..Modify(name, "VerifyPeer", 0), "changed to verify nothing")
		Do $$$AssertNotTrue(##class(Contrast.Setup).KeepClientSSL(.why), "then it does not verify")
		Set reason = "the SSL configuration "_name_" does not verify the server's certificate"
		Do $$$AssertEquals(..Verdict(), name_" 0 "_file_" "_reason, "kept as not verifying, with the reason")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Kept(name, .why), "a process that may not read %SYS refuses it")
		Do $$$AssertEquals(why, reason, "with that reason")

		Do $$$AssertStatusOK(..Modify(name, "VerifyPeer", 1), "put right")
		Do $$$AssertTrue(##class(Contrast.Weather.Live).Tls(name, .why), "the next check that reads %SYS passes: "_why)
		Do $$$AssertEquals(..Verdict(), name_" 1 "_file_" ", "and keeps it as verifying again")

		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Kept("ISC.FeatureTracker.SSL.Config", .why), "no verdict is kept on another configuration")
		Do $$$AssertEquals(why, "the SSL configuration ISC.FeatureTracker.SSL.Config could not be read, and no verdict on it is kept", "with its reason")
		Set ^Contrast.Config("clientSSL") = $ListBuild(name, 1, "/no/such/folder/ca.crt", "")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Kept(name, .why), "a kept certificate file that cannot be read is refused")
		Do $$$AssertEquals(why, "the certificate file /no/such/folder/ca.crt of the SSL configuration "_name_" cannot be read", "with its reason")
		Kill ^Contrast.Config("clientSSL")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Live).Kept(name, .why), "with no verdict kept, it is refused")
		Do $$$AssertEquals(why, "the SSL configuration "_name_" could not be read, and no verdict on it is kept", "with its reason")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do $$$AssertStatusOK(..Restore(name, .kept), "the configuration put back")
	Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(), "and kept as verifying")
	Do $$$AssertEquals(..Verdict(), name_" 1 "_file_" ", "as at the start")
}

/// Every start keeps the verdict again in its last step (<method>Contrast.Setup.AtStart</method>): with none kept, the
/// step keeps the configuration as verifying, with its certificate file, in this namespace, where a request to
/// Contrast's API goes by it. On the Docker route no other step of a start keeps it.
Method TestKeptAtStart()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL, file = ##class(Contrast.Setup).#CAFILE
	Try {
		Kill ^Contrast.Config("clientSSL")
		Do $$$AssertStatusOK(##class(Contrast.Setup).AtStart(), "a start's last step runs")
		Do $$$AssertEquals(..Verdict(), name_" 1 "_file_" ", "and keeps the verdict on the configuration")
		Do $$$AssertTrue(##class(Contrast.Weather.Live).Kept(name, .why), "which a process that may not read %SYS goes by: "_why)
		Do $$$AssertEquals(..InSys(), 0, "and it writes nothing of Contrast's in %SYS")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	// Whatever the assertions said, the verdict ends kept, so a fault here cannot fail a later class.
	Do:$Get(^Contrast.Config("clientSSL"))="" ##class(Contrast.Setup).KeepClientSSL()
}

/// With the product's address https, a request to Contrast's API that reads the product (the product's record of a
/// shortage's decision issue) makes its call over the install's configuration, checking the server's name, although
/// such a request may not read %SYS: it goes by the kept verdict. The address is a TLS server of the test's own on the
/// instance's loopback, whose certificate a test authority issued for <code>localhost</code>; the configuration trusts
/// that authority while the test runs, and the server answers every request 503. Once the configuration no longer
/// verifies, the same request makes no call and no connection, and says why in its log line.
/// <p>For a few seconds, instance wide: the product's address, and the configuration's certificate file and its
/// verify setting, all put back at the end; the production's own calls to the product meet the same server meanwhile.
/// Run it where no other class runs at the same time.</p>
Method TestHttpsFromApiRequest()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL, setting = "CONTRAST_PRODUCT_API_BASE"
	Set had = ($Data(^Contrast.Config("setting", setting), was) # 2)
	If '$$$AssertTrue(..Read(name, .kept), "the configuration exists before") Quit
	Set folder = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("pem"))_"contrast-client-"_$Job)
	Set row = ..DecisionIssue()
	If '$$$AssertTrue($IsObject(row), "the base workspace has a shortage's decision issue raised in the product") Quit
	Set path = "/shortages/"_row.episodeId_"/product-record?decisionIssueId="_row.id
	Try {
		If '$$$AssertEquals(##class(Contrast.Test.Weather).Certificates(folder), "", "a test authority and a certificate for localhost are made") Quit
		Do $$$AssertStatusOK(..Modify(name, "CAFile", folder_"ca.crt"), "the configuration trusts the test authority")
		Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(.why), "and is kept as verifying: "_why)
		If '$$$AssertTrue(..Serve(folder, "verified", .port), "the test's TLS server listens") Quit
		Set cid = "c-client-https-"_$Job_"-1", mark = ##class(Contrast.Test.API).LastLogId()
		Kill ^Contrast.ProductRecord(row.workspaceId, row.generation, row.id)
		Set ^Contrast.Config("setting", setting) = "https://localhost:"_port_"/api/SC"
		Set sc = ##class(Contrast.Test.API).Http("GET", path, cid, .status, .headers, .text)
		Do ..PutBack(setting, had, $Get(was))
		Do ..Served("verified", .seen)
		Do $$$AssertStatusOK(sc, "the request is answered")
		Do $$$AssertEquals(status, 200, "200: "_$Extract(text, 1, 200))
		Set want = "GET /api/SC/scdata/v1/issues/"_row.productIssueUid_" 503 "
		Do $$$AssertTrue(..Logged(mark, cid, "product_call") [ want, "the request's call reached the server and was answered: "_..Logged(mark, cid, "product_call"))
		Do $$$AssertEquals(..Logged(mark, cid, "product_record_no_call"), "", "and no line says no call was made")
		Do $$$AssertTrue($ListFind(seen("lines"), "GET /api/SC/scdata/v1/issues/"_row.productIssueUid_" HTTP/1.1"), "the server read that request over a verified connection")

		Do $$$AssertStatusOK(..Modify(name, "VerifyPeer", 0), "the configuration changed to verify nothing")
		Do $$$AssertNotTrue(##class(Contrast.Setup).KeepClientSSL(), "and kept as not verifying")
		If '$$$AssertTrue(..Serve(folder, "refused", .port), "the test's TLS server listens again") Quit
		Set cid = "c-client-https-"_$Job_"-2", mark = ##class(Contrast.Test.API).LastLogId()
		Kill ^Contrast.ProductRecord(row.workspaceId, row.generation, row.id)
		Set ^Contrast.Config("setting", setting) = "https://localhost:"_port_"/api/SC"
		Set sc = ##class(Contrast.Test.API).Http("GET", path, cid, .status, .headers, .text)
		Do ..PutBack(setting, had, $Get(was))
		Do ..Served("refused", .seen)
		Do $$$AssertEquals(status, 200, "200: "_$Extract(text, 1, 200))
		Set want = "no call made: the SSL configuration "_name_" does not verify the server's certificate"
		Do $$$AssertTrue(..Logged(mark, cid, "product_record_no_call") [ want, "no call made, and the log line says why: "_..Logged(mark, cid, "product_record_no_call"))
		Do $$$AssertEquals(seen("accepts"), 0, "no connection reached the server")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(setting, had, $Get(was))
	Do ..Served("verified", .seen), ..Served("refused", .seen)
	Kill ^Contrast.ProductRecord(row.workspaceId, row.generation, row.id)
	Do $$$AssertStatusOK(..Restore(name, .kept), "the configuration put back")
	Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(), "and kept as verifying")
	Kill @..#SERVED
	Do $$$AssertTrue(##class(%File).RemoveDirectoryTree(folder), "the test authority's files are removed")
}

/// The check of a configuration in a process that may read the system database but not the security database the
/// configurations are kept in: Contrast's service role and a role of the test's own with read on the system database,
/// and nothing of the security database. Such a process is past the permission check, so the read itself meets the
/// error: the check fails closed, 0, and says the configuration could not be read, never that it does not exist, and
/// does not fall back to the kept verdict. For the install's configuration that verdict is kept as not verifying, with
/// the reason; the test keeps it as verifying again at the end, and removes its user and role.
Method TestInspectReadFails()
{
	Set name = ##class(Contrast.Setup).#CLIENTSSL, file = ##class(Contrast.Setup).#CAFILE
	Set user = "ContrastTestInspect"_$Job, password = ..Password()
	Try {
		Set sc = ..MakeReader(user, password, .security)
		If '$$$AssertStatusOK(sc, "a user is made that may read the system database but not "_security) Quit
		Set out = ..TlsAs(user, password, name, security)
		If '$$$AssertTrue(out [ "STATE ", "its process signs in and checks the configuration: "_$Translate(out, $Char(10), " ")) Quit
		Do $$$AssertEquals(..Field(out, "SYSTEM"), 1, "that process may read the system database, so it is past the permission check")
		Do $$$AssertEquals(..Field(out, "SECURITY"), 0, "and may not read "_security)
		Do $$$AssertEquals(..Field(out, "STATE"), 0, "the check fails closed")
		Set why = ..Field(out, "WHY")
		Do $$$AssertTrue($Extract(why, 1, $Length("the SSL configuration "_name_" could not be read: ")) = ("the SSL configuration "_name_" could not be read: "), "and says the configuration could not be read: "_why)
		Do $$$AssertNotTrue(why [ "does not exist", "not that it does not exist")
		Do $$$AssertEquals(..Verdict(), name_" 0  "_why, "the verdict on the install's configuration is kept as not verifying, with that reason")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do $$$AssertStatusOK(..DropReader(user), "the test's user and role are removed")
	Do $$$AssertTrue(##class(Contrast.Setup).KeepClientSSL(), "the configuration is kept as verifying again")
	Do $$$AssertEquals(..Verdict(), name_" 1 "_file_" ", "as at the start")
}

/// A password for a test's own user, made of random bytes; never written anywhere.
ClassMethod Password() As %String
{
	Quit "Ct1-"_$Translate($System.Encryption.Base64Encode($System.Encryption.GenCryptRand(18)), "+/=", "xyz")
}

/// Makes <var>user</var> with Contrast's service role and a role of its own, its name followed by <code>Role</code>:
/// the use of the login service, read and write on the databases this namespace's code and data live in, and read on
/// the system database. <var>security</var> is the resource of the security database, which neither role holds.
ClassMethod MakeReader(user As %String, password As %String, Output security As %String) As %Status
{
	Set ns = $Namespace, resources = "%Service_Login:U,%DB_IRISSYS:R", security = ""
	New $Namespace
	Set $Namespace = "%SYS"
	Try {
		If $$$ISOK(##class(Config.Databases).Get("IRISSECURITY", .props)) {
			Set db = ##class(SYS.Database).%OpenId(props("Directory"))
			Set:$IsObject(db) security = db.ResourceName
		}
		If security = "" Set sc = $$$ERROR($$$GeneralError, "the security database was not found") Quit
		Set dests = $ListBuild(##class(%SYS.Namespace).GetRoutineDest(ns), ##class(%SYS.Namespace).GetGlobalDest(ns))
		Set p = 0
		While $ListNext(dests, p, dest) {
			Set db = ##class(SYS.Database).%OpenId($Piece(dest, "^", $Length(dest, "^")))
			Continue:'$IsObject(db)
			Continue:(","_resources_",")[(","_db.ResourceName_":RW,")
			Set resources = resources_","_db.ResourceName_":RW"
		}
		Do ..DropReader(user)
		Set sc = ##class(Security.Roles).Create(user_"Role", "a test's role without the security database", resources)
		If $$$ISOK(sc) Set sc = ##class(Security.Users).Create(user, user_"Role,Contrast_ServiceRole", password, "test user", ns, "", "", 0, 1, "made by a test, removed after it")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Removes <var>user</var> and its role when they exist.
ClassMethod DropReader(user As %String) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS", sc = $$$OK
	If ##class(Security.Users).Exists(user) Set sc = ##class(Security.Users).Delete(user)
	If ##class(Security.Roles).Exists(user_"Role") Set sc = $$$ADDSC(sc, ##class(Security.Roles).Delete(user_"Role"))
	Quit sc
}

/// Runs <method>Contrast.Weather.Live.Tls</method> on <var>name</var> in a process of its own signed in as
/// <var>user</var>, and returns what it wrote (<method>TlsJob</method>) once that process has ended, thirty seconds
/// at most.
ClassMethod TlsAs(user As %String, password As %String, name As %String, security As %String) As %String
{
	Set file = ##class(%File).TempFilename("txt"), out = ""
	Job ##class(Contrast.Test.Client).TlsJob(user, password, name, security, file)::10
	If '$Test Quit "the process was not started"
	Set child = $ZChild, t0 = $ZHorolog
	While $Data(^$JOB(child)) && (($ZHorolog - t0) < 30) { Hang 0.2 }
	Set stream = ##class(%Stream.FileCharacter).%New()
	If $$$ISOK(stream.LinkToFile(file)) {
		While 'stream.AtEnd { Set out = out_stream.Read(32000) }
	}
	Kill stream
	Do ##class(%File).Delete(file)
	Quit out
}

/// Run as a process of its own by <method>TlsAs</method>: signs in as <var>user</var>, then writes to <var>file</var>
/// whether it may read the system database (<code>SYSTEM</code>) and the security database, whose resource is
/// <var>security</var> (<code>SECURITY</code>),
/// and the check's answer on <var>name</var> (<code>STATE</code>) with its reason (<code>WHY</code>), a line each.
ClassMethod TlsJob(user As %String, password As %String, name As %String, security As %String, file As %String) [ Internal ]
{
	Open file:"WNS":5
	Quit:'$Test
	Set ok = $System.Security.Login(user, password)
	Use file
	If 'ok {
		Write "LOGIN failed", !
	} Else {
		Try {
			Write "SYSTEM ", $System.Security.Check("%DB_IRISSYS", "READ"), !
			Write "SECURITY ", $System.Security.Check(security, "READ"), !
			Set state = ##class(Contrast.Weather.Live).Tls(name, .why)
			Write "STATE ", state, !
			Write "WHY ", why, !
		} Catch ex {
			Write "ERROR ", ex.DisplayString(), !
		}
	}
	Close file
}

/// The value of the line of <var>out</var> that starts with <var>key</var> and a space; "" when there is none.
ClassMethod Field(out As %String, key As %String) As %String
{
	For i = 1:1:$Length(out, $Char(10)) {
		Set line = $ZStrip($Piece(out, $Char(10), i), ">", $Char(13))
		If $Piece(line, " ", 1) = key Quit
		Set line = ""
	}
	Quit $Piece(line, " ", 2, *)
}

/// Whether %SYS holds the global of Contrast's settings, which belongs in Contrast's own namespace.
ClassMethod InSys() As %Boolean
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit ''$Data(^Contrast.Config)
}

/// The kept verdict as text: name, verifies, certificate file and why, separated by spaces.
ClassMethod Verdict() As %String
{
	Set record = $Get(^Contrast.Config("clientSSL"))
	Quit $ListGet(record, 1)_" "_$ListGet(record, 2)_" "_$ListGet(record, 3)_" "_$ListGet(record, 4)
}

/// The base workspace's first shortage decision issue raised in the product (not simulated, with the product's uid),
/// waiting up to 150 seconds for the start to raise it; "" when there is none.
ClassMethod DecisionIssue() As Contrast.Data.DecisionIssue
{
	Set sql = "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND subjectKind = 'shortage' AND simulated = 0 AND productIssueUid IS NOT NULL ORDER BY raisedAt, id"
	Set deadline = $ZHorolog + 150, row = ""
	While $ZHorolog < deadline {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
		If rs.%Next() {
			Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", rs.id, 0)
			Quit:$IsObject(row)
		}
		Hang 5
	}
	Quit row
}

/// Puts setting <var>name</var> back as it was: <var>value</var> when <var>had</var>, otherwise no stored value.
ClassMethod PutBack(name As %String, had As %Boolean, value As %String)
{
	If had {
		Set ^Contrast.Config("setting", name) = value
	} Else {
		Kill ^Contrast.Config("setting", name)
	}
}

/// The texts of our log's lines for <var>event</var> written after the row <var>after</var> that carry the correlation
/// id <var>cid</var>, one after another.
ClassMethod Logged(after As %Integer, cid As %String, event As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? ORDER BY ID", after, event)
	While rs.%Next() {
		If rs.Text [ (""""_cid_"""") Set out = out_$Select(out = "": "", 1: " | ")_rs.Text
	}
	Quit out
}

/// Starts the test's TLS server <var>name</var> in a job, with the certificate in <var>folder</var>, and waits until it
/// listens; <var>port</var> is its port.
ClassMethod Serve(folder As %String, name As %String, Output port As %Integer) As %Boolean
{
	Kill @..#SERVED@(name)
	Set port = ""
	Job ##class(Contrast.Test.Client).Answer503(folder, name)::10
	If '$Test Quit 0
	For i = 1:1:100 {
		Set port = $Get(@..#SERVED@(name, "port"))
		Quit:port'=""
		Quit:$Data(@..#SERVED@(name, "ended"))
		Hang 0.2
	}
	Quit port '= ""
}

/// Stops the test's TLS server <var>name</var>, if it runs, and waits for it to end: <var>seen</var> holds the
/// connections it accepted and, in <code>seen("lines")</code>, the first line of each request it read.
ClassMethod Served(name As %String, Output seen)
{
	Kill seen
	If $Data(@..#SERVED@(name, "port")) && '$Data(@..#SERVED@(name, "ended")) {
		Set @..#SERVED@(name, "stop") = 1
		For i = 1:1:100 {
			Quit:$Data(@..#SERVED@(name, "ended"))
			Hang 0.2
		}
	}
	Set seen("accepts") = $Get(@..#SERVED@(name, "accepts"), -1), seen("lines") = ""
	Set n = ""
	For {
		Set n = $Order(@..#SERVED@(name, "lines", n), 1, line)
		Quit:n=""
		Set seen("lines") = seen("lines")_$ListBuild(line)
	}
}

/// Runs in a job: a TLS server on the loopback with the certificate in <var>folder</var>, on a port the system picks.
/// It answers every request 503 with a short JSON body, until it is told to stop (or a minute has passed), and keeps
/// under <var>name</var> the connections it accepted and the first line of each request, nothing else of it.
ClassMethod Answer503(folder As %String, name As %String) [ Language = python ]
{
	import os, socket, ssl, time, iris
	box = iris.gref("^IRIS.Temp.ContrastTestClient")
	accepts = 0
	lines = 0
	try:
		context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
		context.load_cert_chain(os.path.join(folder, "server.crt"), os.path.join(folder, "server.key"))
		listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
		listener.bind(("127.0.0.1", 0))
		listener.listen(8)
		listener.settimeout(0.2)
		box.set([name, "port"], listener.getsockname()[1])
	except Exception as error:
		box.set([name, "error"], str(error)[:300])
		box.set([name, "ended"], 1)
		return
	ends = time.time() + 60
	while box.data([name, "stop"]) == 0 and time.time() < ends:
		try:
			connection, _ = listener.accept()
		except socket.timeout:
			continue
		accepts += 1
		box.set([name, "accepts"], accepts)
		connection.settimeout(5)
		try:
			secure = context.wrap_socket(connection, server_side=True)
		except (ssl.SSLError, OSError):
			connection.close()
			continue
		data = b""
		try:
			while b"\r\n\r\n" not in data and len(data) < 65536:
				chunk = secure.recv(4096)
				if not chunk:
					break
				data += chunk
		except (ssl.SSLError, OSError):
			pass
		if b"\r\n" in data:
			lines += 1
			box.set([name, "lines", lines], data.split(b"\r\n", 1)[0][:300].decode("latin-1"))
			body = b'{"Message": "the test server answers every request 503"}'
			try:
				secure.sendall(b"HTTP/1.1 503 Service Unavailable\r\nContent-Type: application/json\r\nContent-Length: " + str(len(body)).encode() + b"\r\nConnection: close\r\n\r\n" + body)
			except (ssl.SSLError, OSError):
				pass
		try:
			secure.close()
		except OSError:
			pass
	box.set([name, "accepts"], accepts)
	listener.close()
	box.set([name, "ended"], 1)
}

/// Where the product's client <var>client</var> (<code>Issues</code>, <code>Kpi</code>, <code>Attributes</code> or
/// <code>Inventory</code>) would send a call now, before anything is sent (its <code>Target</code>); "" with
/// <var>why</var> when it would make none.
ClassMethod ProductTarget(client As %String, Output why As %String) As %DynamicObject
{
	Set why = ""
	Quit $ClassMethod("Contrast.Product."_client, "Target", .why)
}

/// The names of <var>object</var>'s fields, in order, separated by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set out = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set out = out_$Select(out = "": "", 1: ",")_key }
	Quit out
}

/// The properties of configuration <var>name</var> in %SYS; 0 when it does not exist.
ClassMethod Read(name As %String, Output props) As %Boolean
{
	Kill props
	New $Namespace
	Set $Namespace = "%SYS"
	If '##class(Security.SSLConfigs).Exists(name) Quit 0
	Quit ''##class(Security.SSLConfigs).Get(name, .props)
}

/// Sets one property of configuration <var>name</var>.
ClassMethod Modify(name As %String, property As %String, value As %String) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	Set props(property) = value
	Quit ##class(Security.SSLConfigs).Modify(name, .props)
}

/// Removes configuration <var>name</var>.
ClassMethod Drop(name As %String) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit ##class(Security.SSLConfigs).Delete(name)
}

/// The names of every SSL configuration in %SYS.
ClassMethod Names() As %List
{
	New $Namespace
	Set $Namespace = "%SYS"
	Set names = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Name FROM Security.SSLConfigs")
	While rs.%Next() { Set names = names_$ListBuild(rs.%Get("Name")) }
	Quit names
}

/// The properties whose values differ between <var>a</var> and <var>b</var>, as <code>name=a/b</code>; "" when none.
ClassMethod Differences(ByRef a, ByRef b) As %String
{
	Set out = "", name = ""
	For {
		Set name = $Order(a(name))
		Quit:name=""
		If $Get(b(name)) '= a(name) Set out = out_" "_name_"="_a(name)_"/"_$Get(b(name))
	}
	For {
		Set name = $Order(b(name))
		Quit:name=""
		If '$Data(a(name)) Set out = out_" "_name_"=/"_b(name)
	}
	Quit $ZStrip(out, "<W")
}

}
