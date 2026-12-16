/// The read-only account of a report outside the instance: the IRIS user <code>contrast_report</code> with the role
/// <code>Contrast_ReportRole</code>, which may read the two report views over SQL and no other table or view of the
/// product or of Contrast. Like every IRIS user it can read the instance's SQL catalogue (INFORMATION_SCHEMA) and load
/// diagnostics (%SQL_Diag).
/// <p>The account exists only while the setting <code>CONTRAST_REPORT_PASSWORD</code> gives it a password: the report's
/// own Compose file, <code>docker-compose.report.yml</code>, passes that setting to the instance, and the default start
/// passes nothing, so a default start has no such account. There is no default password. In demo mode the account is
/// never made, whatever the setting says. Every start applies the setting again (<method>AtStart</method>): a password
/// set makes or updates the account, and no password removes it.</p>
/// <p>What the role holds: the privilege <code>SELECT</code> on <parameter>VIEWS</parameter> and on nothing else; read
/// access to the namespace's database, which reading a view needs and which writes nothing; and the use of the SQL
/// service, by which a report tool's driver connects. It holds no product role, no table of the product or of Contrast,
/// no write and no procedure: SQL refuses everything else.</p>
Class Contrast.Report.Account [ Abstract ]
{

/// The account's IRIS user.
Parameter USER = "contrast_report";

/// The account's role. IRIS refuses a role and a user whose names differ only in case, so the role's name ends in
/// <code>Role</code>.
Parameter ROLE = "Contrast_ReportRole";

/// The two views the account may read, and nothing else.
Parameter VIEWS = "Contrast_Report.OutstandingShipments,Contrast_Report.Suppliers";

/// The role's resources: read the namespace's database, which reading a view needs, and use the SQL service, by which
/// a driver connects.
Parameter RESOURCES = "%DB_SC:R,%Service_SQL:U";

/// The namespace of the views.
Parameter NAMESPACE = "SC";

/// The text at the start of a user's comment or a role's description that marks it as Contrast's, as on Contrast's
/// other users and roles.
Parameter MARKER = "Contrast:";

/// Applies the setting at a start: the password of <code>CONTRAST_REPORT_PASSWORD</code>, read here and never
/// stored, or none in demo mode. With no password the account is removed. Returns an error with one sentence, which
/// never holds the password.
ClassMethod AtStart() As %Status
{
	Quit ..ApplySetting($SYSTEM.Util.GetEnviron("CONTRAST_REPORT_PASSWORD"), ##class(Contrast.Setup).Setting("CONTRAST_DEMO"))
}

/// <method>Apply</method> for the setting's <var>password</var> in the mode <var>demo</var> (the value of
/// <code>CONTRAST_DEMO</code>): in demo mode with no password at all, so no account is made and one that exists is
/// removed, and a warning says the password was not used.
ClassMethod ApplySetting(password As %String, demo As %String) As %Status
{
	If (password '= "") && (demo = "1") {
		Do ##class(Contrast.Log).Write("warn", "report_account_demo", "CONTRAST_REPORT_PASSWORD is set, but demo mode makes no report account")
		Set password = ""
	}
	Quit ..Apply(password)
}

/// Makes or updates the account with <var>password</var>, or removes it when <var>password</var> is empty. A user or
/// role of the account's names that does not carry the marker <code>Contrast:</code> is someone else's and is always
/// left as it is: with a password the call then fails, saying so; with none there is nothing of ours to remove, so a
/// start without the report's settings never fails on it.
ClassMethod Apply(password As %String) As %Status
{
	Set sc = $$$OK
	Try {
		If password = "" {
			Set sc = ..Remove()
			Quit
		}
		Set sc = ..Refuse()
		Quit:$$$ISERR(sc)
		Set sc = ..Make(password)
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault("report_account_error", ex.AsStatus())
		Set sc = $$$ERROR($$$GeneralError, ##class(Contrast.Setup).ReadWhy("the report account could not be set"))
	}
	Quit sc
}

/// Whether the account exists now: its user carries the marker.
ClassMethod Exists() As %Boolean
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit:'##class(Security.Users).Exists(..#USER) 0
	Kill props
	Quit:$$$ISERR(##class(Security.Users).Get(..#USER, .props)) 0
	Quit ..Marked($Get(props("Comment")))
}

/// An error when the user or the role exists without the marker, else OK.
ClassMethod Refuse() As %Status [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	If ##class(Security.Users).Exists(..#USER) {
		Kill props
		Do ##class(Security.Users).Get(..#USER, .props)
		If '..Marked($Get(props("Comment"))) {
			Quit $$$ERROR($$$GeneralError, "the user " _ ..#USER _ " exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Users)")
		}
	}
	If ##class(Security.Roles).Exists(..#ROLE) {
		Kill props
		Do ##class(Security.Roles).Get(..#ROLE, .props)
		If '..Marked($Get(props("Description"))) {
			Quit $$$ERROR($$$GeneralError, "the role " _ ..#ROLE _ " exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Roles)")
		}
	}
	Quit $$$OK
}

/// Makes or updates the role, its two grants and the user, in that order, so the user never holds a role that grants
/// more than the views.
ClassMethod Make(password As %String) As %Status [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Set description = "Contrast: reads the two report views over SQL, and nothing else"
	If ##class(Security.Roles).Exists(..#ROLE) {
		Kill props
		Set props("Description") = description, props("Resources") = ..#RESOURCES, props("GrantedRoles") = ""
		Set sc = ##class(Security.Roles).Modify(..#ROLE, .props)
	} Else {
		Set sc = ##class(Security.Roles).Create(..#ROLE, description, ..#RESOURCES, "")
	}
	If $$$ISERR(sc) Quit ..Fault("the role " _ ..#ROLE _ " could not be saved", sc)
	Set sc = ..Grants("GRANT SELECT ON ", " TO ")
	Quit:$$$ISERR(sc) sc
	Kill props
	Set props("Roles") = ..#ROLE, props("Comment") = "Contrast: reads the two report views over SQL; exists only while CONTRAST_REPORT_PASSWORD is set"
	Set props("FullName") = "Report reader (Contrast)", props("Password") = password, props("ChangePassword") = 0, props("Enabled") = 1
	If ##class(Security.Users).Exists(..#USER) {
		Set sc = ##class(Security.Users).Modify(..#USER, .props)
	} Else {
		Set sc = ##class(Security.Users).Create(..#USER, ..#ROLE, password, props("FullName"), "", "", "", 0, 1, props("Comment"))
	}
	// The status of a refused password names the rule it broke, never the password.
	If $$$ISERR(sc) Quit ..Fault("the user " _ ..#USER _ " could not be saved (a password IRIS refuses is one cause)", sc)
	Quit $$$OK
}

/// Removes the user, the role's two grants and the role, each where it exists and carries the marker.
ClassMethod Remove() As %Status [ Private ]
{
	If ..Exists() {
		New $Namespace
		Set $Namespace = "%SYS"
		Set sc = ##class(Security.Users).Delete(..#USER)
		If $$$ISERR(sc) Quit ..Fault("the user " _ ..#USER _ " could not be removed", sc)
	}
	New $Namespace
	Set $Namespace = "%SYS"
	Quit:'##class(Security.Roles).Exists(..#ROLE) $$$OK
	Kill props
	Quit:$$$ISERR(##class(Security.Roles).Get(..#ROLE, .props)) $$$OK
	Quit:'..Marked($Get(props("Description"))) $$$OK
	Set sc = ..Grants("REVOKE SELECT ON ", " FROM ")
	Quit:$$$ISERR(sc) sc
	Set $Namespace = "%SYS"
	Set sc = ##class(Security.Roles).Delete(..#ROLE)
	If $$$ISERR(sc) Quit ..Fault("the role " _ ..#ROLE _ " could not be removed", sc)
	Quit $$$OK
}

/// Runs <var>verb</var> view <var>link</var> role for each view of <parameter>VIEWS</parameter>, in the views'
/// namespace.
ClassMethod Grants(verb As %String, link As %String) As %Status [ Private ]
{
	New $Namespace
	Set $Namespace = ..#NAMESPACE
	Set views = $ListFromString(..#VIEWS), sc = $$$OK
	For i = 1:1:$ListLength(views) {
		Set statement = verb _ $List(views, i) _ link _ ..#ROLE
		Set rs = ##class(%SQL.Statement).%ExecDirect(, statement)
		If rs.%SQLCODE < 0 {
			Set sc = ..Fault("the role " _ ..#ROLE _ " could not be given or relieved of its SQL privileges", $$$ERROR($$$SQLError, rs.%SQLCODE, statement _ ": " _ rs.%Message))
			Quit
		}
	}
	Quit sc
}

/// Whether a comment or description carries <parameter>MARKER</parameter>. It is this class's own, so it runs in %SYS,
/// where Contrast's other classes are not mapped.
ClassMethod Marked(text As %String) As %Boolean [ Private ]
{
	Quit $Extract(text, 1, $Length(..#MARKER)) = ..#MARKER
}

/// The error of a call whose cause is the system's: its text as one error line of our log, and the sentence that says
/// what failed and where to read why. It writes in the views' namespace, where the log is.
ClassMethod Fault(what As %String, sc As %Status) As %Status [ Private ]
{
	// Called from %SYS too, where Contrast's log is not mapped.
	New $Namespace
	Set $Namespace = ..#NAMESPACE
	Do ##class(Contrast.Setup).LogFault("report_account_error", sc)
	Quit $$$ERROR($$$GeneralError, ##class(Contrast.Setup).ReadWhy(what))
}

}
