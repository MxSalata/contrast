/// <p><b>In short.</b> Runs stage <code>code</code> after the module's load: the seven install steps and the checks
/// that make the stage done. The install enters by <method>Run</method> and by the step methods
/// <method>Step1Roles</method> to <method>Step7Python</method>, in order; <method>Verify</method> checks the result. It
/// never changes a role, a user or a web application that does not carry the marker <code>Contrast:</code>, and a
/// failing step's status never holds a password.</p>
/// Stage <code>code</code> after the module's load: the seven install steps, and the checks that make the stage done.
/// <p>The module's install calls the step methods in order, one line each, and stops at the first error. A failing
/// step's status names the step and the call that failed, and never holds a password. Every step is safe to repeat:
/// it checks before it creates, corrects what is ours, and changes nothing that is not.</p>
/// <p>What is ours: an IRIS role or web application whose <code>Description</code>, or an IRIS user whose
/// <code>Comment</code>, starts with the marker <code>Contrast:</code>; and, by their fixed names, the workflow roles,
/// the workflow users whose IRIS users carry the marker, and the credential <code>ContrastProductAPI</code>.</p>
Class Contrast.Stage.Code [ Abstract ]
{

/// The text at the start of a description or comment that marks an object as Contrast's.
Parameter MARKER = "Contrast:";

/// The start of the check's sentence while the package manager does not list the module yet.
Parameter NOTLISTED = "the package manager lists no module contrast";

/// The module root when nothing passes one: where the image keeps the module.
Parameter ROOT = "/opt/contrast/app/";

/// The web application of the planning board's files.
Parameter WEBAPP = "/contrast";

/// The web application of our REST API.
Parameter APIAPP = "/contrast/api/v1";

/// The web application of the warehouse dashboard.
Parameter BIAPP = "/contrast/bi";

/// The application role of <code>/contrast/api/v1</code>. IRIS refuses a role and a user whose names differ only in
/// case, and <code>contrast_service</code> is the user, so the role's name ends in <code>Role</code>.
Parameter SERVICEROLE = "Contrast_ServiceRole";

/// The role of a person who reads the warehouse dashboard, beside the user <code>contrast_viewer</code>.
Parameter VIEWERROLE = "Contrast_ViewerRole";

/// The role of a person who reads the product's worklist, beside the user <code>contrast_worklist</code>.
Parameter WORKLISTROLE = "Contrast_WorklistRole";

/// The production credential our server signs in to the product with.
Parameter CREDENTIAL = "ContrastProductAPI";

/// The dashboard the install restores.
Parameter DASHBOARD = "Contrast/Warehouse.dashboard";

/// Runs the seven steps in order with the image's module root, for a start with no module load. <var>mode</var> is
/// not used: the install steps are the same for every data load mode.
ClassMethod Run(mode As %String = "", Output detail As %String) As %Status
{
	Set detail = "", sc = $$$OK, root = ..#ROOT
	For step = "Step1Roles", "Step2Workflow", "Step3Credential", "Step4Attributes", "Step5LateCubes", "Step6WebApps", "Step7Python" {
		Set sc = $ClassMethod($ClassName(), step, root)
		Quit:$$$ISERR(sc)
	}
	Set detail = $Select($$$ISOK(sc): "install steps 1 to 7 done", 1: ..Text(sc))
	Quit sc
}

/// The checks that make stage <code>code</code> done, each failing with its own detail: our classes and the two late
/// cubes compiled, and their listings readable by <code>contrast_service</code>; the engine imports and its version is the one recorded; the three web applications have their
/// settings; both custom attributes exist (waiting up to 120 s for the product to answer); the dashboard exists; and
/// IPM lists module <code>contrast</code>, at the version of the image's <code>module.xml</code> where that file exists.
ClassMethod Verify(Output detail As %String) As %Status
{
	Set detail = ""
	Try {
		Set detail = ..Compiled()
		Quit:detail'=""
		Set detail = ..ListingsGranted()
		Quit:detail'=""
		Set detail = ..EngineRecorded()
		Quit:detail'=""
		Set detail = ..WebAppsHold()
		Quit:detail'=""
		If '##class(Contrast.Product.Attributes).Exist(.attributes, 120) {
			Set detail = ..AttributesSentence(attributes)
			Quit
		}
		If '##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(..#DASHBOARD) {
			Set detail = "the dashboard " _ ..#DASHBOARD _ " does not exist: " _ ..Again("makes it")
			Quit
		}
		Set detail = ..Registered()
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault("stage_code_error", ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("stage code's check stopped on an error")
	}
	If detail '= "" {
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set detail = "stage code verified"
	Quit $$$OK
}

/// Step 1: our IRIS roles and users, with generated passwords kept in <method>UsersFile</method>, and the service
/// role's SQL privileges. Before it creates anything it refuses a role or user that has one of our names without the
/// marker.
ClassMethod Step1Roles(root As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Do ..RoleTable(.roles, .users)
		New $Namespace
		Set $Namespace = "%SYS"
		Set name = ""
		For {
			Set name = $Order(roles(name))
			Quit:name=""
			If ##class(Security.Roles).Exists(name), '..Marked(..RoleDescription(name)) {
				Set sc = $$$ERROR($$$GeneralError, "the role " _ name _ " exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Roles)")
				Quit
			}
		}
		Quit:$$$ISERR(sc)
		For {
			Set name = $Order(users(name))
			Quit:name=""
			If ##class(Security.Users).Exists(name), '..Marked(..UserComment(name)) {
				Set sc = $$$ERROR($$$GeneralError, "the user " _ name _ " exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Users)")
				Quit
			}
		}
		Quit:$$$ISERR(sc)
		Set sc = ..Passwords(.password, 1)
		Quit:$$$ISERR(sc)
		For {
			Set name = $Order(roles(name), 1, row)
			Quit:name=""
			If ##class(Security.Roles).Exists(name) {
				Kill props
				Set props("Description") = $List(row, 1), props("Resources") = $List(row, 2), props("GrantedRoles") = ""
				Set sc = ##class(Security.Roles).Modify(name, .props)
			} Else {
				Set sc = ##class(Security.Roles).Create(name, $List(row, 1), $List(row, 2), "")
			}
			If $$$ISERR(sc) {
				Set sc = ..Fault("the role " _ name _ " could not be saved", sc)
				Quit
			}
		}
		Quit:$$$ISERR(sc)
		For {
			Set name = $Order(users(name), 1, row)
			Quit:name=""
			Kill props
			Set props("Roles") = $List(row, 1), props("Comment") = $List(row, 2), props("FullName") = $List(row, 3)
			Set props("Password") = password(name), props("ChangePassword") = 0, props("Enabled") = 1
			If ##class(Security.Users).Exists(name) {
				Set sc = ##class(Security.Users).Modify(name, .props)
			} Else {
				Set sc = ##class(Security.Users).Create(name, $List(row, 1), password(name), $List(row, 3), "", "", "", 0, 1, $List(row, 2))
			}
			If $$$ISERR(sc) {
				Set sc = ..Fault("the user " _ name _ " could not be saved", sc)
				Quit
			}
		}
		Quit:$$$ISERR(sc)
		Set sc = ..Grant()
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit ..StepStatus("Step1Roles", sc)
}

/// Step 2: the workflow roles and the workflow users, each user a member of its roles. The workflow user names equal
/// the IRIS user names exactly, in lower case, or a person's inbox stays empty.
ClassMethod Step2Workflow(root As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Do ..WorkflowTable(.members)
		Set sc = ..WorkflowMembers(.members)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit ..StepStatus("Step2Workflow", sc)
}

/// Step 3: the production credential <code>ContrastProductAPI</code>, complete: user <code>contrast_service</code> and
/// its password from <method>UsersFile</method>. It sets the credential again from the file every time it runs, so the
/// start of every later stage, and every start after the first, finds it complete.
ClassMethod Step3Credential(root As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Set sc = ..Passwords(.password, 0)
		Quit:$$$ISERR(sc)
		If $Get(password("contrast_service")) = "" {
			Set sc = $$$ERROR($$$GeneralError, ..UsersFile() _ " holds no password for contrast_service: " _ ##class(Contrast.Setup).FromClean())
			Quit
		}
		Set sc = ##class(Ens.Config.Credentials).SetCredential(..#CREDENTIAL, "contrast_service", password("contrast_service"), 1)
		If $$$ISERR(sc) {
			Set sc = ..Fault("the production credential " _ ..#CREDENTIAL _ " could not be set", sc)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit ..StepStatus("Step3Credential", sc)
}

/// Step 4: the two custom attributes, through <class>Contrast.Product.Attributes</class>. The product may still be
/// starting, so the first read waits up to 120 s for it to answer, and so does each call that creates one.
ClassMethod Step4Attributes(root As %String) As %Status
{
	Set sc = $$$OK
	Try {
		If ##class(Contrast.Product.Attributes).Exist(.detail, 120) {
			Quit
		}
		// Exist's documented detail for a product that never answered in the wait is "product API did not answer in
		// <n> s at <base>". Only then is the read given up as a failure; any other detail means an attribute is
		// missing, or the read was refused, and Create is the next call (it names its own failure).
		If detail [ "did not answer" {
			Set sc = $$$ERROR($$$GeneralError, ..AttributesSentence(detail))
			Quit
		}
		Set sc = ##class(Contrast.Product.Attributes).Create(.detail, 120)
		If $$$ISERR(sc) Set sc = $$$ERROR($$$GeneralError, ..AttributesSentence(detail, 1))
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit ..StepStatus("Step4Attributes", sc)
}

/// Step 5: loads and compiles the two cubes over product records from the module's <code>late/</code> folder, then
/// lets the product's API user read their listings (<method>GrantListings</method>). They read the custom attributes,
/// so they compile only after step 4. They are never built here.
ClassMethod Step5LateCubes(root As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Set dir = root _ "late/Contrast/Cube/"
		If '##class(%File).DirectoryExists(dir) {
			Set sc = $$$ERROR($$$GeneralError, "the folder late/Contrast/Cube is missing: " _ ##class(Contrast.Setup).PutBack("late/Contrast/Cube", 1))
			Quit
		}
		Set sc = $SYSTEM.OBJ.LoadDir(dir, "ck-d", .errors, 1)
		If $$$ISERR(sc) {
			Set sc = ..Fault("the cubes in late/Contrast/Cube did not compile", sc)
			Quit
		}
		Set sc = ..GrantListings()
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit ..StepStatus("Step5LateCubes", sc)
}

/// Step 6: the three web applications, each carrying the marker. An application that exists with the marker is ours and
/// gets its settings back; one without it is left alone and fails the step (the module's preflight refuses it first).
ClassMethod Step6WebApps(root As %String) As %Status
{
	Set sc = $$$OK
	Try {
		// The route is read here, in the namespace Contrast runs in, before the applications are made in %SYS.
		Set route = $Select($Get(^Contrast.Config("route")) = "docker": "docker", 1: "ipm")
		New $Namespace
		Set $Namespace = "%SYS"
		For app = ..#WEBAPP, ..#APIAPP, ..#BIAPP {
			Kill props, current
			Do ..AppProperties(app, root, .props, route)
			If ##class(Security.Applications).Exists(app) {
				Set sc = ##class(Security.Applications).Get(app, .current)
				Quit:$$$ISERR(sc)
				If '..Marked($Get(current("Description"))) {
					Set sc = $$$ERROR($$$GeneralError, "the web application " _ app _ " exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Applications > Web Applications)")
					Quit
				}
				Set sc = ##class(Security.Applications).Modify(app, .props)
			} Else {
				Set sc = ##class(Security.Applications).Create(app, .props)
			}
			If $$$ISERR(sc) {
				Set sc = ..Fault("the web application " _ app _ " could not be saved", sc)
				Quit
			}
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit ..StepStatus("Step6WebApps", sc)
}

/// Step 7: where the engine's Python code is, the engine's version as it reports it, the module's version, and the
/// install values minted once: the installation id, the address salt, and the services' switch, off until the last
/// stage turns it on. None of these is ever overwritten once minted, so a second install changes nothing.
ClassMethod Step7Python(root As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Set ^Contrast.Config("pythonPath") = ..PythonFolder(root)
		Try {
			Set engine = ##class(Contrast.Engine).Module().version()
		} Catch ex {
			Do ##class(Contrast.Log).Write("error", "stage_code_error", $Extract(ex.DisplayString(), 1, 500))
			Set sc = $$$ERROR($$$GeneralError, ##class(Contrast.Setup).ReadWhy("the allocation engine in python/contrast_engine did not import"))
		}
		Quit:$$$ISERR(sc)
		Set ^Contrast.Config("engineVersion") = engine
		Set version = ..ModuleVersion(root)
		If version = "" {
			Set sc = $$$ERROR($$$GeneralError, "module.xml is missing and the package manager lists no module contrast, so its version is not known: " _ ##class(Contrast.Setup).PutBack("module.xml", 1))
			Quit
		}
		Set ^Contrast.Config("version") = version
		If $Get(^Contrast.Config("installationId")) = "" {
			Set ^Contrast.Config("installationId") = ..Random(8, "0123456789abcdef")
		}
		If $Get(^Contrast.Config("addressSalt")) = "" {
			Set ^Contrast.Config("addressSalt") = ..Random(32, "0123456789abcdef")
		}
		If '$Data(^Contrast.Config("triggers")) {
			Set ^Contrast.Config("triggers") = 0
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit ..StepStatus("Step7Python", sc)
}

/// Our IRIS roles and users. <var>roles(name)</var> is <code>$ListBuild(description, resources)</code>;
/// <var>users(name)</var> is <code>$ListBuild(roles, comment, full name)</code>. This table is the one place a role's
/// resources or a user's roles are set.
/// <p>The service role is the application role of the public API and holds the namespace's data alone, and read
/// access to the secondary database of SC, where the production keeps each credential's password: without it the
/// credential that signs in to the product's API reads with an empty password in a web request, and every call
/// answers 401. A call that needs more runs in the production instead. <code>contrast_service</code> holds the product's own API roles
/// for the calls our server makes: data model, records, and analytics (KPIs and issues). The two workflow users hold
/// no role: nobody signs in as them, and our server acts in their name. The viewer role reads the dashboard and opens
/// its pivots in the Analyzer; it holds no <code>%DeepSee_AnalyzerEdit</code>, which saving a pivot asks for. The
/// worklist role holds <code>%Ens_Portal:U</code> alone, the least the product's worklist page signs in with: the page
/// lists every open task (its query has no user filter), while a task's contents, the production, the messages, the
/// SQL page and the dialog that completes or reassigns a task each ask for a resource it does not hold.</p>
ClassMethod RoleTable(Output roles, Output users)
{
	Kill roles, users
	Set roles(..#SERVICEROLE) = $ListBuild("Contrast: application role of /contrast/api/v1, least privilege on SC", "%DB_SC:RW,%DB_SCSECONDARY:R")
	Set roles(..#VIEWERROLE) = $ListBuild("Contrast: reads the warehouse dashboard and opens its pivots in the Analyzer at /contrast/bi/", "%DeepSee_Portal:U,%DeepSee_Analyzer:U,%DB_SC:RW")
	Set users("contrast_service") = $ListBuild("SC_SC_API_Datamodel_Admin,SC_SC_API_CRUD,SC_SC_API_Analytics", "Contrast: our server's account for the product's REST API", "Contrast service")
	Set users("contrast_sam") = $ListBuild("", "Contrast: workflow user for decision and inspection tasks; nobody signs in as it", "Sam (Contrast)")
	Set users("contrast_packer") = $ListBuild("", "Contrast: workflow user for packing tasks; nobody signs in as it", "Packer (Contrast)")
	Set users("contrast_viewer") = $ListBuild(..#VIEWERROLE, "Contrast: signs in to the warehouse dashboard at /contrast/bi/", "Dashboard viewer (Contrast)")
	Set roles(..#WORKLISTROLE) = $ListBuild("Contrast: lists the open tasks on the product's worklist page", "%Ens_Portal:U")
	Set users("contrast_worklist") = $ListBuild(..#WORKLISTROLE, "Contrast: signs in to the product's worklist, which lists the open tasks", "Worklist reader (Contrast)")
}

/// The SQL privileges of the service role, each <code>$ListBuild(privileges, object)</code>. A request through the API
/// runs with that role alone, and SQL checks privileges where the database's resource does not: without these a query
/// by <class>%SQL.Statement</class> answers SQLCODE -99. They reach no further than the role's <code>%DB_SC:RW</code>:
/// our own tables; reading the product's tables the application reads, which are the 17 tables the supplied files
/// fill, by name; reading the product's workflow tasks; and reading the notes of the product's scenario runs.
ClassMethod GrantTable(Output grants)
{
	Kill grants
	Set grants($Increment(grants)) = $ListBuild("SELECT, INSERT, UPDATE, DELETE", "SCHEMA Contrast_Data")
	Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) {
		Set grants($Increment(grants)) = $ListBuild("SELECT", "SC_Data." _ file.table)
	}
	Set grants($Increment(grants)) = $ListBuild("SELECT", "EnsLib_Workflow.TaskResponse")
	Set grants($Increment(grants)) = $ListBuild("SELECT", "SC_Core_Analytics_SAM_Data.ContextParameter")
}

/// The listing tables of the two late cubes. The product's forced issue check reads a cube's listing as the signed-in
/// user, so <code>contrast_service</code> needs <code>SELECT</code> on each, or the check answers 500.
ClassMethod ListingTables() As %List
{
	Quit $ListBuild("Contrast_Cube_DecisionProduct.Listing", "Contrast_Cube_HumidityLocation.Listing")
}

/// Grants <code>contrast_service</code> <code>SELECT</code> on each table of <method>ListingTables</method>, in
/// namespace SC. It runs at every install and upgrade, after the cubes compile, because a recompiled cube may make its
/// listing table again. The grant goes to the user, not the service role: the user holds the product's API roles only.
ClassMethod GrantListings() As %Status [ Private ]
{
	New $Namespace
	Set $Namespace = "SC"
	Set tables = ..ListingTables(), sc = $$$OK
	For i = 1:1:$ListLength(tables) {
		Set statement = "GRANT SELECT ON " _ $List(tables, i) _ " TO contrast_service"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, statement)
		If rs.%SQLCODE < 0 {
			Set sc = ..Fault("the product's API user contrast_service could not be given its SQL privileges", $$$ERROR($$$SQLError, rs.%SQLCODE, statement _ ": " _ rs.%Message))
			Quit
		}
	}
	Quit sc
}

/// "" when <code>contrast_service</code> may read every table of <method>ListingTables</method>; else the first it
/// may not.
ClassMethod ListingsGranted() As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "SC"
	Set tables = ..ListingTables()
	For i = 1:1:$ListLength(tables) {
		If '$SYSTEM.SQL.Security.CheckPrivilege("contrast_service", 1, $List(tables, i), "s", "SC") {
			Quit:$Get(missing)'=""
			Set missing = "the product's API user contrast_service may not read " _ $List(tables, i) _ ": " _ ..Again("grants it")
		}
	}
	Quit $Get(missing)
}

/// Grants the SQL privileges of <method>GrantTable</method> to the service role, in namespace SC. A grant that is
/// already held is granted again, which changes nothing.
ClassMethod Grant() As %Status [ Private ]
{
	New $Namespace
	Set $Namespace = "SC"
	Do ..GrantTable(.grants)
	Set sc = $$$OK
	For i = 1:1:$Get(grants) {
		Set statement = "GRANT " _ $List(grants(i), 1) _ " ON " _ $List(grants(i), 2) _ " TO " _ ..#SERVICEROLE
		Set rs = ##class(%SQL.Statement).%ExecDirect(, statement)
		If rs.%SQLCODE < 0 {
			Set sc = ..Fault("the role " _ ..#SERVICEROLE _ " could not be given its SQL privileges", $$$ERROR($$$SQLError, rs.%SQLCODE, statement _ ": " _ rs.%Message))
			Quit
		}
	}
	Quit sc
}

/// The workflow roles and who is in each: <var>members(role)</var> is a list of workflow user names, and
/// <var>members(role)</var> with no user still makes the role. The inspection tasks have a role of their own,
/// <code>ContrastInspectors</code>, so the instance's administrator, <code>SuperUser</code>, can
/// answer them in the product's own Workflow inbox without ever seeing a decision task, which is answered on
/// Contrast's page only (an answer in the inbox would leave its issue in workflow). <code>SuperUser</code> becomes a
/// workflow user of that role and of no other, and gains no IRIS role or privilege.
ClassMethod WorkflowTable(Output members)
{
	Kill members
	Set members("ContrastDecisions") = $ListBuild("contrast_sam")
	Set members("ContrastInspection") = $ListBuild("contrast_sam")
	Set members("ContrastInspectors") = $ListBuild("contrast_sam", "SuperUser")
	Set members("ContrastPacking") = $ListBuild("contrast_packer")
}

/// Creates each workflow role, workflow user and membership of <var>members</var> that is missing. This method holds
/// every workflow role and membership call.
ClassMethod WorkflowMembers(ByRef members) As %Status [ Private ]
{
	Set sc = $$$OK, role = ""
	For {
		Set role = $Order(members(role), 1, list)
		Quit:role=""
		If '##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role) {
			Set sc = ##class(EnsLib.Workflow.RoleDefinition).CreateRole(role)
			If $$$ISERR(sc) {
				Set sc = ..Fault("the workflow role " _ role _ " could not be made", sc)
				Quit
			}
		}
		Set p = 0
		While $ListNext(list, p, user) {
			If '##class(EnsLib.Workflow.UserDefinition).%ExistsId(user) {
				Set sc = ##class(EnsLib.Workflow.UserDefinition).CreateUser(user, user)
				If $$$ISERR(sc) {
					Set sc = ..Fault("the workflow user " _ user _ " could not be made", sc)
					Quit
				}
			}
			If '##class(EnsLib.Workflow.RoleMembership).%ExistsId(role _ "||" _ user) {
				Set sc = ##class(EnsLib.Workflow.RoleDefinition).AddUserToRole(role, user)
				If $$$ISERR(sc) {
					Set sc = ..Fault("the workflow user " _ user _ " could not be put in the role " _ role, sc)
					Quit
				}
			}
		}
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// The settings of one of our web applications, as <class>Security.Applications</class> takes them.
/// <p><code>/contrast</code> serves the planning board's files. On the Docker route (<var>route</var>
/// <code>docker</code>) it runs no class: the gateway in front of it sends the bare address <code>/contrast/</code> to
/// <code>index.html</code>. On an install into an existing instance no such gateway stands in front, and an
/// application that serves files by itself answers its bare address with an empty 404, so there it names
/// <class>Contrast.Stage.PageFiles</class>, which sends the bare address to the page and serves the same folder, under
/// the service role, which a class of ours needs to run for a reader who has not signed in.
/// <code>/contrast/api/v1</code> is the
/// REST API, unauthenticated, lifted to the service role alone. <code>/contrast/bi</code> shows the IRIS BI
/// dashboard to a person who signs in, with Analytics on for this application only.</p>
ClassMethod AppProperties(app As %String, root As %String, Output props, route As %String = "docker")
{
	Kill props
	Set props("NameSpace") = "SC", props("Enabled") = 1, props("IsNameSpaceDefault") = 0
	If app = ..#WEBAPP {
		Set props("Description") = ..#MARKER _ " the planning board's files"
		Set props("Path") = ..WebFolder(root), props("ServeFiles") = 1, props("Recurse") = 1
		Set props("AutheEnabled") = 64, props("MatchRoles") = "", props("DispatchClass") = ""
		Set props("AutoCompile") = 0, props("CSPZENEnabled") = 0, props("InbndWebServicesEnabled") = 0, props("DeepSeeEnabled") = 0
		If route '= "docker" {
			Set props("DispatchClass") = "Contrast.Stage.PageFiles", props("MatchRoles") = ":" _ ..#SERVICEROLE, props("CSPZENEnabled") = 1
		}
	} ElseIf app = ..#APIAPP {
		Set props("Description") = ..#MARKER _ " the REST API of the planning board"
		Set props("DispatchClass") = "Contrast.API.Dispatch", props("Path") = "", props("ServeFiles") = 0, props("Recurse") = 1
		Set props("AutheEnabled") = 64, props("MatchRoles") = ":" _ ..#SERVICEROLE
		// A REST dispatch class runs only where class pages are enabled, and only for the paths below the application
		// when it recurses; without either, the request falls to /contrast and answers 404.
		Set props("AutoCompile") = 0, props("CSPZENEnabled") = 1, props("InbndWebServicesEnabled") = 0, props("DeepSeeEnabled") = 0
	} ElseIf app = ..#BIAPP {
		Set props("Description") = ..#MARKER _ " the warehouse dashboard, for a person who signs in"
		Set props("DispatchClass") = "", props("Path") = ..BIFolder(), props("ServeFiles") = 1, props("Recurse") = 1
		Set props("AutheEnabled") = 32, props("MatchRoles") = ""
		Set props("CSPZENEnabled") = 1, props("DeepSeeEnabled") = 1
	}
}

/// The folder <code>/contrast</code> serves: the module's built front end.
ClassMethod WebFolder(root As %String) As %String
{
	Quit root _ "web/dist/"
}

/// The folder behind <code>/contrast/bi</code>: the namespace's own pages, which the dashboard viewer's page uses.
ClassMethod BIFolder() As %String
{
	Quit ##class(%File).NormalizeDirectory("csp/sc", $SYSTEM.Util.InstallDirectory())
}

/// Where the engine's Python package is: the module root's <code>python/</code> folder, which
/// <class>Contrast.Engine</class> puts on the Python path.
ClassMethod PythonFolder(root As %String) As %String
{
	Quit root _ "python/"
}

/// The file of our generated passwords: one line per user, the user name, one space, the password. It sits in the
/// instance's manager folder (on the durable volume with Docker), readable by the instance's owner alone.
ClassMethod UsersFile() As %String
{
	Quit ##class(%File).NormalizeDirectory("contrast", $SYSTEM.Util.ManagerDirectory()) _ "users.txt"
}

/// The password of the dashboard's read-only user <code>contrast_viewer</code> as <method>UsersFile</method> keeps it,
/// for the board of a local install to show beside the dashboard's link; "" when the file or its line cannot be read.
/// No other user's password is ever read out by this method.
ClassMethod ViewerPassword() As %String
{
	Set password = ""
	Try {
		If $$$ISOK(..Passwords(.all)) Set password = $Get(all("contrast_viewer"))
	} Catch {
		Set password = ""
	}
	Quit password
}

/// The password of the worklist's user <code>contrast_worklist</code> as <method>UsersFile</method> keeps it, for the
/// board of a local install to show beside the worklist's link; "" when the file or its line cannot be read.
ClassMethod WorklistPassword() As %String
{
	Set password = ""
	Try {
		If $$$ISOK(..Passwords(.all)) Set password = $Get(all("contrast_worklist"))
	} Catch {
		Set password = ""
	}
	Quit password
}

/// Reads <method>UsersFile</method> into <var>password(user)</var>. With <var>make</var> 1 it first generates the
/// password of each user of <method>RoleTable</method> that has none (24 letters and digits) and writes the file back.
ClassMethod Passwords(Output password, make As %Boolean = 0) As %Status [ Private ]
{
	Kill password
	Set sc = $$$OK, file = ..UsersFile()
	If ##class(%File).Exists(file) {
		Set stream = ##class(%Stream.FileCharacter).%New()
		Set sc = stream.LinkToFile(file)
		Quit:$$$ISERR(sc) sc
		While 'stream.AtEnd {
			Set line = $ZStrip(stream.ReadLine(), "<>W")
			Continue:line=""
			Set password($Piece(line, " ")) = $Piece(line, " ", 2, *)
		}
		Kill stream
	}
	Quit:'make sc
	Do ..RoleTable(, .users)
	Set name = "", changed = 0
	For {
		Set name = $Order(users(name))
		Quit:name=""
		If $Get(password(name)) = "" {
			Set password(name) = ..Random(24, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"), changed = 1
		}
	}
	Quit:'changed sc
	Set dir = ##class(%File).GetDirectory(file)
	If '##class(%File).DirectoryExists(dir), '##class(%File).CreateDirectoryChain(dir) {
		Quit $$$ERROR($$$GeneralError, "the folder " _ dir _ " could not be created: " _ ##class(Contrast.Setup).FromClean())
	}
	// The folder is closed to everyone but the instance's owner before any password is written into it.
	If $ZF(-100, "", "chmod", "700", dir) '= 0 {
		Quit $$$ERROR($$$GeneralError, "the folder " _ dir _ " could not be closed to the instance's owner alone: " _ ##class(Contrast.Setup).FromClean())
	}
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set sc = stream.LinkToFile(file)
	Quit:$$$ISERR(sc) sc
	Set name = ""
	For {
		Set name = $Order(password(name), 1, value)
		Quit:name=""
		Do stream.WriteLine(name _ " " _ value)
	}
	Set sc = stream.%Save()
	Kill stream
	Quit:$$$ISERR(sc) sc
	If $ZF(-100, "", "chmod", "600", file) '= 0 {
		Quit $$$ERROR($$$GeneralError, file _ " could not be made readable by the instance's owner alone: " _ ##class(Contrast.Setup).FromClean())
	}
	Quit sc
}

/// <var>length</var> characters drawn evenly from <var>alphabet</var> with the system's cryptographic generator.
ClassMethod Random(length As %Integer, alphabet As %String) As %String
{
	Set out = "", n = $Length(alphabet), limit = 256 \ n * n
	While $Length(out) < length {
		Set bytes = $SYSTEM.Encryption.GenCryptRand(length)
		For i = 1:1:$Length(bytes) {
			Set b = $Ascii(bytes, i)
			// A byte at or above the last whole multiple of the alphabet's size would favour its first characters.
			Continue:b>=limit
			Set out = out _ $Extract(alphabet, b # n + 1)
			Quit:$Length(out)=length
		}
	}
	Quit out
}

/// The module's version: IPM's record of module <code>contrast</code> when there is one, else the
/// <code>Version</code> of <var>root</var>'s <code>module.xml</code>, else "".
ClassMethod ModuleVersion(root As %String) As %String
{
	Set version = ..Installed()
	Quit:version'="" version
	Quit ..FileVersion(root _ "module.xml")
}

/// The version IPM lists for module <code>contrast</code>, or "" when IPM is absent or the module is not registered.
ClassMethod Installed() As %String [ Private ]
{
	Set version = ""
	Try {
		If ##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Storage.Module"), $ClassMethod("%IPM.Storage.Module", "NameExists", "contrast", .id) {
			Set module = $ClassMethod("%IPM.Storage.Module", "%OpenId", id)
			Set:$IsObject(module) version = module.VersionString
		}
	} Catch {
		Set version = ""
	}
	Quit version
}

/// The text of the <code>Version</code> element of a <code>module.xml</code>, or "" when the file or the element is
/// missing.
ClassMethod FileVersion(file As %String) As %String [ Private ]
{
	Quit:'##class(%File).Exists(file) ""
	Set stream = ##class(%Stream.FileCharacter).%New(), text = ""
	Quit:$$$ISERR(stream.LinkToFile(file)) ""
	While 'stream.AtEnd {
		Set text = text _ stream.Read(32000)
	}
	Set start = $Find(text, "<Version>")
	Quit:'start ""
	Quit $ZStrip($Extract(text, start, $Find(text, "</Version>", start) - 11), "<>W")
}

/// "" when every class of ours, the two late cubes among them, is compiled; else the first that is not. A class counts
/// as compiled when its compiled form exists: whether it is up to date is not asked, since a custom attribute added
/// later to a product class leaves the cubes over that class out of date while they still work. Classes the compiler
/// generates beside a business process have a definition and never a compiled form of their own, so they are left out.
ClassMethod Compiled() As %String [ Private ]
{
	For cube = "Contrast.Cube.DecisionProduct", "Contrast.Cube.HumidityLocation" {
		If '##class(%Dictionary.CompiledClass).%ExistsId(cube) {
			Quit:$Get(missing)'=""
			Set missing = "the cube late/" _ $Translate(cube, ".", "/") _ ".cls is not compiled: " _ ..Again("compiles it")
		}
	}
	Quit:$Get(missing)'="" missing
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Name FROM %Dictionary.ClassDefinition WHERE Name %STARTSWITH 'Contrast.' AND (GeneratedBy IS NULL OR GeneratedBy = '')")
	While rs.%Next() {
		Set name = rs.%Get("Name")
		If '##class(%Dictionary.CompiledClass).%ExistsId(name) {
			Quit
		}
		Set name = ""
	}
	Quit:$Get(name)'="" "src/" _ $Translate(name, ".", "/") _ ".cls is not compiled: " _ ..Again("compiles it")
	Quit ""
}

/// "" when the engine imports and its version is the one stage <code>code</code> recorded; else what differs.
ClassMethod EngineRecorded() As %String [ Private ]
{
	Set recorded = $Get(^Contrast.Config("engineVersion"))
	Try {
		Set version = ##class(Contrast.Engine).Module().version()
	} Catch ex {
		Quit
	}
	If '$Data(version) {
		Do ##class(Contrast.Log).Write("error", "stage_code_error", $Extract(ex.DisplayString(), 1, 500))
		Quit ##class(Contrast.Setup).ReadWhy("the allocation engine in python/contrast_engine did not import")
	}
	Quit:recorded="" "the install recorded no version of the allocation engine: " _ ..Again("records it")
	Quit:version'=recorded "the allocation engine is version " _ version _ ", but the install recorded " _ recorded _ ": " _ ..Again("records it")
	Quit ""
}

/// "" when each of the three web applications exists, carries the marker and has the settings of
/// <method>AppProperties</method>, and the folder <code>/contrast</code> serves holds the page
/// (<method>PageHolds</method>); else the first that differs. The path of <code>/contrast</code> is checked by its
/// form, since the root it was installed from is not kept. It reads the instance as it is now, so
/// <method>Contrast.Setup:Verify</method> runs it each time rather than reading this stage's stored state.
ClassMethod WebAppsHold() As %String [ Internal ]
{
	// The route is read here, in the namespace Contrast runs in, before the applications are read in %SYS.
	Set route = $Get(^Contrast.Config("route"))
	New $Namespace
	Set $Namespace = "%SYS"
	Set out = ""
	For app = ..#WEBAPP, ..#APIAPP, ..#BIAPP {
		If '##class(Security.Applications).Exists(app) {
			Set out = "the web application " _ app _ " does not exist: " _ ..Again("makes it")
			Quit
		}
		Kill current, props
		Do ##class(Security.Applications).Get(app, .current)
		Do ..AppProperties(app, ..#ROOT, .props, $Select(route = "docker": "docker", 1: "ipm"))
		Set key = ""
		For {
			Set key = $Order(props(key), 1, want)
			Quit:key=""
			Set have = $Get(current(key))
			If key = "Path", app = ..#WEBAPP {
				Set ok = ($Extract(have, *-8, *) = "web/dist/") && ##class(%File).DirectoryExists(have)
			} ElseIf key = "MatchRoles" {
				Set ok = ($ZStrip(have, "<", ":") = $ZStrip(want, "<", ":"))
			} Else {
				Set ok = (have = want)
			}
			If 'ok {
				Set out = "the web application " _ app _ " has " _ key _ " " _ have _ ", not " _ want _ ": " _ ..Again("sets it")
				Quit
			}
		}
		Quit:out'=""
		If app = ..#WEBAPP Set out = ..PageHolds($Get(current("Path")), route)
		Quit:out'=""
	}
	Quit out
}

/// "" when <var>folder</var>, the folder <code>/contrast</code> serves, holds the page's entry file
/// <code>index.html</code>; else what is missing and what to do, in the words of <var>route</var>
/// (<code>^Contrast.Config("route")</code>, read by the caller in the namespace Contrast runs in). The page is the module's built
/// front end: on the Docker route the image holds a copy of the tree's <code>web/dist/</code>, so the container made
/// again from an image built from a tree that has it puts it back; on the package manager's route it is served from the
/// folder the module was installed from, so it comes back with an install from a copy that has it.
ClassMethod PageHolds(folder As %String, route As %String) As %String [ Internal ]
{
	Set file = ##class(%File).NormalizeFilename("index.html", folder)
	If ##class(%File).Exists(file) Quit ""
	If route = "docker" {
		Quit "the page's file index.html is not in " _ folder _ ": run docker compose up -d --force-recreate --wait in a tree whose web/dist/ holds it"
	}
	Quit "the page's file index.html is not in " _ folder _ ": install again from a copy of Contrast whose web/dist/ holds it"
}

/// "" when IPM lists module <code>contrast</code>, at the version of the image's <code>module.xml</code> where that file
/// exists; else the detail that says what is installed.
ClassMethod Registered() As %String [ Private ]
{
	Set found = ..Installed()
	Quit:found="" ..#NOTLISTED _ ": " _ ..Again("registers it")
	Set image = ..FileVersion(..#ROOT _ "module.xml")
	Quit:(image'="")&&(image'=found) "the package manager lists module contrast " _ found _ ", but this image holds " _ image _ ": " _ ..Again("installs it")
	Quit ""
}

/// The description of an IRIS role, or "". Called in %SYS.
ClassMethod RoleDescription(name As %String) As %String [ Private ]
{
	Kill props
	Quit:$$$ISERR(##class(Security.Roles).Get(name, .props)) ""
	Quit $Get(props("Description"))
}

/// The comment of an IRIS user, or "". Called in %SYS.
ClassMethod UserComment(name As %String) As %String [ Private ]
{
	Kill props
	Quit:$$$ISERR(##class(Security.Users).Get(name, .props)) ""
	Quit $Get(props("Comment"))
}

/// Whether a description or comment carries our marker.
ClassMethod Marked(text As %String) As %Boolean
{
	Quit $Extract(text, 1, $Length(..#MARKER)) = ..#MARKER
}

/// A step's status: OK, or one sentence for the reader. A sentence composed here (error 5001) is passed on as it is;
/// any other error is the system's own, whose text goes to our log, and the sentence says what the step could not do
/// and where that line is.
ClassMethod StepStatus(step As %String, sc As %Status) As %Status [ Private ]
{
	Quit:$$$ISOK(sc) sc
	If $SYSTEM.Status.GetErrorCodes(sc) = 5001 Quit $$$ERROR($$$GeneralError, ..Text(sc))
	Set what = $Case(step,
		"Step1Roles": "Contrast's roles and users could not be made",
		"Step2Workflow": "Contrast's workflow roles and users could not be made",
		"Step3Credential": "the production credential " _ ..#CREDENTIAL _ " could not be set",
		"Step4Attributes": "the product's custom attributes could not be made",
		"Step5LateCubes": "the cubes in late/Contrast/Cube could not be compiled",
		"Step6WebApps": "Contrast's web applications could not be made",
		: "the allocation engine could not be set up")
	Quit ..Fault(what, sc)
}

/// The error of a step whose cause is the system's: <var>sc</var>'s text as one error line of our log, and the
/// sentence that says <var>what</var> failed and where to read why.
ClassMethod Fault(what As %String, sc As %Status) As %Status [ Private ]
{
	Do ##class(Contrast.Setup).LogFault("stage_code_error", sc)
	Quit $$$ERROR($$$GeneralError, ##class(Contrast.Setup).ReadWhy(what))
}

/// What puts right a part of the install that a later check finds missing or changed: the install's steps run again,
/// and <var>does</var> says what they do to it. On the Docker route a new start runs them, since the stage is then
/// marked failed; on the IPM route the install is run again.
ClassMethod Again(does As %String) As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start Contrast again, and the install " _ does _ " again"
	Quit "run the install again, which " _ does _ " again"
}

/// What the product's answer about the custom attributes means for the reader. <var>detail</var> is the attribute
/// reader's: a product that did not answer, or could not be reached, names the address (and how long it waited); with <var>making</var> it is the
/// answer to the attributes' creation. An attribute that exists with another type cannot be changed, so only a fresh
/// instance puts it right: a start from clean on the Docker route, an install on another instance on the package
/// manager's route.
ClassMethod AttributesSentence(detail As %String, making As %Boolean = 0) As %String
{
	Set silent = ##class(Contrast.Setup).ApiSilent(detail)
	Quit:silent'="" silent
	// The product cannot change or remove an attribute, and uninstalling Contrast leaves it: only a fresh instance has
	// none, which on the Docker route is a start from clean (the instance lives on the volume).
	If detail [ "cannot be changed or removed" {
		If $Get(^Contrast.Config("route")) = "docker" Quit $Piece(detail, ";", 1) _ ": " _ ##class(Contrast.Setup).FromClean()
		Quit $Piece(detail, ";", 1) _ ", and the product cannot change or remove an attribute: " _ ##class(Contrast.Setup).FreshInstance()
	}
	Do ##class(Contrast.Log).Write("error", "stage_code_error", $Extract(detail, 1, 500))
	Quit ##class(Contrast.Setup).ReadWhy("the product's custom attributes contrastDecisionRequired and contrastHumidityAlert " _ $Select(making: "could not be made", 1: "could not be read"))
}

/// The text of a status without its error number.
ClassMethod Text(sc As %Status) As %String [ Private ]
{
	Set text = $SYSTEM.Status.GetErrorText(sc)
	If text ?1"ERROR #"1.N1": ".E {
		Set text = $Piece(text, ": ", 2, *)
	}
	Quit text
}

}
