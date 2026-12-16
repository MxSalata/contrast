/// The address of the client that sent the request being answered, in the form every limit by address counts: an IPv4
/// address whole, an IPv6 address by its first 64 bits. It is read in one place so that every route counts the same
/// client in the same form.
/// <p>On a local install the web gateway reaches the instance straight from the browser, so the address is the peer
/// address the gateway reports, and a forwarding header is never read: anyone could send one. On the public demo
/// (<code>CONTRAST_DEMO=1</code>) every request comes through the demo's edge, which writes
/// <code>X-Forwarded-For</code> itself as exactly one address, the visitor's, and drops whatever a client sent in its
/// place; the peer address there is the edge's own, the same for every visitor, so it is never used.</p>
/// <p>An IPv6 host is given a whole block of 2^64 addresses by its provider and can send each request from a new one,
/// so an IPv6 client is counted by its block, the first 64 bits: otherwise one host would be a new visitor with every
/// request, use up the demo's places for everyone and lock real visitors out. Rotating private addresses stay inside
/// the block too, so an honest visitor is counted once.</p>
Class Contrast.API.Client [ Abstract ]
{

/// The address the client of the current request is counted under, in one canonical form, or the empty string when
/// there is no request or no such address: an IPv4 address whole (<code>203.0.113.7</code>), an IPv6 address as its
/// first 64 bits written as a prefix (<code>2001:db8:1:2::/64</code>, see <method>Canonical</method>). This is the
/// value every limit by address counts and the value a visitor's source is kept as: a caller uses it as it is.
/// <p>The empty string means the client cannot be told apart from others: on the demo, the edge's header is missing, is
/// not exactly one valid address, or holds a loopback or unspecified address, which no visitor from the internet has.
/// A caller then creates no visitor workspace and says so plainly, so a limit per address is never skipped and visitors
/// are never counted together under one address.</p>
ClassMethod Address() As %String
{
	If '$IsObject($Get(%request)) Quit ""
	Quit ..AddressOf(%request, ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
}

/// The address the client of <var>request</var> is counted under in the mode <var>demo</var> (1 for the public demo, 0
/// for a local install), by the rules of <method>Address</method>.
ClassMethod AddressOf(request As %CSP.Request, demo As %Boolean) As %String
{
	Set text = $Get(request.CgiEnvs($Select(demo: "HTTP_X_FORWARDED_FOR", 1: "REMOTE_ADDR")))
	// On the demo every visitor comes from the internet through the edge: a loopback or unspecified address there was
	// lost on the way, and counting it would put every such request under one address.
	If demo && ..NoVisitor(..Canonical(text)) Quit ""
	Quit ..Canonical(text, 1)
}

/// <var>text</var> as one address in its canonical form, or the empty string when it is not exactly one valid IPv4 or
/// IPv6 address. Spaces around the address are ignored; a list (a comma), a port, brackets or a zone are not one
/// address. IPv4 is four decimal parts from 0 to 255 without leading zeros. IPv6 is written as RFC 5952 says: lower
/// case, no leading zeros in a group, the longest run of two or more zero groups (the first of equal runs) written
/// as <code>::</code>. An IPv4 address written as IPv6 (<code>::ffff:192.0.2.1</code>) is the same client as the IPv4
/// one, so it is given in the IPv4 form.
/// <p>With <var>prefix</var> 1, an IPv6 address is given as its first 64 bits: the last four groups set to zero, written
/// in the same canonical form, then <code>/64</code> (<code>2001:db8:1:2:a:b:c:d</code> gives
/// <code>2001:db8:1:2::/64</code>). An IPv4 address, and one written as IPv6, is given whole either way.</p>
ClassMethod Canonical(text As %String, prefix As %Boolean = 0) As %String
{
	Set text = $ZStrip(text, "<>W")
	If (text = "") || ($Length(text) > 45) || (text [ ",") || (text [ " ") || (text [ $Char(9)) Quit ""
	If text '[ ":" Quit ..IPv4(text)
	Quit ..IPv6(text, prefix)
}

/// 1 when <var>address</var>, in canonical form, is a loopback address (<code>127.0.0.0/8</code>, <code>::1</code>) or
/// an unspecified one (<code>0.0.0.0</code>, <code>::</code>); also 1 for the empty string.
ClassMethod NoVisitor(address As %String) As %Boolean [ Private ]
{
	If address = "" Quit 1
	If (address = "0.0.0.0") || (address = "::") || (address = "::1") Quit 1
	Quit (address '[ ":") && ($Piece(address, ".", 1) = "127")
}

/// Four decimal parts from 0 to 255 without leading zeros, or the empty string. Only the ASCII digits count: the
/// pattern code for a digit also takes the digits of other scripts, which would read as a different address.
ClassMethod IPv4(text As %String) As %String [ Private ]
{
	If $Length(text, ".") '= 4 Quit ""
	Set out = "", bad = 0
	For i = 1:1:4 {
		Set part = $Piece(text, ".", i)
		If ($Length(part) < 1) || ($Length(part) > 3) || ($Translate(part, "0123456789") '= "") ||(($Length(part) > 1) && ($Extract(part) = "0")) || (part > 255) {
			Set bad = 1
			Quit
		}
		Set out = out_$Select(i = 1: "", 1: ".")_(+part)
	}
	Quit $Select(bad: "", 1: out)
}

/// Eight groups of up to four hexadecimal digits, with at most one <code>::</code> standing for one or more zero
/// groups and an IPv4 address allowed as the last two; given in the canonical form (with <var>prefix</var> 1, its first
/// 64 bits as a <code>/64</code> prefix), or the empty string.
ClassMethod IPv6(text As %String, prefix As %Boolean = 0) As %String [ Private ]
{
	Set text = $ZConvert(text, "L")
	If $Translate(text, "0123456789abcdef:.") '= "" Quit ""
	If $Length(text, "::") > 2 Quit ""
	// An IPv4 address as the last part stands for the last two groups.
	Set last = $Piece(text, ":", $Length(text, ":"))
	If last [ "." {
		Set v4 = ..IPv4(last)
		If v4 = "" Quit ""
		Set high = ($Piece(v4, ".", 1) * 256) + $Piece(v4, ".", 2), low = ($Piece(v4, ".", 3) * 256) + $Piece(v4, ".", 4)
		Set text = $Extract(text, 1, $Length(text) - $Length(last))_$ZConvert($ZHex(high), "L")_":"_$ZConvert($ZHex(low), "L")
	}
	Set double = (text [ "::")
	Set head = $Select(double: $Piece(text, "::", 1), 1: text), tail = $Select(double: $Piece(text, "::", 2), 1: "")
	Set heads = $Select(head = "": 0, 1: $Length(head, ":")), tails = $Select(tail = "": 0, 1: $Length(tail, ":"))
	If double {
		If (heads + tails) > 7 Quit ""
	} ElseIf heads '= 8 {
		Quit ""
	}
	Set n = 0, bad = 0
	For i = 1:1:heads Set n = n + 1, group(n) = $Piece(head, ":", i)
	For i = 1:1:(8 - heads - tails) Set n = n + 1, group(n) = "0"
	For i = 1:1:tails Set n = n + 1, group(n) = $Piece(tail, ":", i)
	For i = 1:1:8 {
		If (group(i) = "") || ($Length(group(i)) > 4) || ($Translate(group(i), "0123456789abcdef") '= "") {
			Set bad = 1
			Quit
		}
		Set value(i) = 0
		For j = 1:1:$Length(group(i)) Set value(i) = (value(i) * 16) + $Find("0123456789abcdef", $Extract(group(i), j)) - 2
	}
	If bad Quit ""
	// The same client as an IPv4 address.
	If (value(1) = 0) && (value(2) = 0) && (value(3) = 0) && (value(4) = 0) && (value(5) = 0) && (value(6) = 65535) {
		Quit (value(7) \ 256)_"."_(value(7) # 256)_"."_(value(8) \ 256)_"."_(value(8) # 256)
	}
	// The first 64 bits: the block one customer of a provider holds.
	If prefix For i = 5:1:8 Set value(i) = 0
	// The longest run of two or more zero groups, the first of equal runs.
	Set best = 0, bestLength = 1, start = 0
	For i = 1:1:9 {
		If (i < 9) && (value(i) = 0) {
			If start = 0 Set start = i
		} ElseIf start {
			If (i - start) > bestLength Set best = start, bestLength = i - start
			Set start = 0
		}
	}
	Set out = ""
	For i = 1:1:8 {
		If best && (i >= best) && (i < (best + bestLength)) {
			If i = best Set out = out_"::"
			Continue
		}
		Set out = out_$Select((out = "") || ($Extract(out, *) = ":"): "", 1: ":")_$ZConvert($ZHex(value(i)), "L")
	}
	Quit out_$Select(prefix: "/64", 1: "")
}

}
