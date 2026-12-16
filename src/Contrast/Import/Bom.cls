/// Loads <code>BOM.csv</code> into <code>SC_Data.BOM</code>. The product's loader leaves the bill of materials out, and
/// the product's own BOM loader expects other headers, so this class reads the file itself.
/// <p>Each header is mapped by its exact string, spaces included, and a file whose header differs is refused.
/// <code>Is Alternate</code> holds <code>NO</code> or <code>YES</code>, which a bit column refuses, so they become 0 and 1;
/// any other value is refused. All rows go in one transaction, or none.</p>
Class Contrast.Import.Bom [ Abstract ]
{

/// The header the file must have, exactly.
Parameter HEADER = "bomid,ProductId,ItemId,Parent Item Id,Quantity,Unit of Measure,Is Alternate,SubstituteFor";

/// The column of <code>SC_Data.BOM</code> each header goes to, in the header's order.
Parameter COLUMNS = "uid,productId,itemId,parentItemId,quantity,unitOfMeasure,isAlternate,substituteFor";

/// Loads <var>file</var> into an empty <code>SC_Data.BOM</code>. <var>rows</var> is the number of rows inserted.
/// Refuses when the table holds any row, and when <method>Parse</method> refuses the file.
ClassMethod Load(file As %String, Output rows As %Integer) As %Status
{
	Set rows = 0, sc = $$$OK
	Try {
		Set held = ..Held()
		If held '= 0 {
			Set sc = $$$ERROR($$$GeneralError, "SC_Data.BOM already holds "_held_" rows: refusing to load BOM.csv")
			Quit
		}
		Set sc = ..Parse(file, .parsed)
		If $$$ISERR(sc) Quit
		TStart
		Set iter = parsed.%GetIterator()
		While iter.%GetNext(.i, .row) {
			Set uid = row.uid, productId = row.productId, itemId = row.itemId, parentItemId = row.parentItemId
			Set quantity = row.quantity, unitOfMeasure = row.unitOfMeasure, isAlternate = row.isAlternate
			Set substituteFor = row.substituteFor
			&sql(INSERT INTO SC_Data.BOM (uid, productId, itemId, parentItemId, quantity, unitOfMeasure, isAlternate, substituteFor)
				VALUES (:uid, :productId, :itemId, :parentItemId, :quantity, :unitOfMeasure, :isAlternate, :substituteFor))
			If SQLCODE < 0 {
				Set sc = $$$ERROR($$$GeneralError, "BOM.csv data row "_(i + 1)_" ("_uid_") was refused by SC_Data.BOM: SQLCODE "_SQLCODE)
				Quit
			}
			Set rows = rows + 1
		}
		If $$$ISERR(sc) {
			TRollback 1
			Set rows = 0
		} Else {
			TCommit
		}
	} Catch ex {
		If $TLevel > 0 TRollback 1
		Set sc = ex.AsStatus(), rows = 0
	}
	Quit sc
}

/// Reads <var>file</var> as UTF-8 with CRLF or LF line ends. <var>parsed</var> holds one object per data row with the
/// eight column names of <parameter>COLUMNS</parameter>: <code>isAlternate</code> 0 or 1, an empty cell as "".
/// Refuses a header other than <parameter>HEADER</parameter>, a row without eight fields, a quoted field and an
/// <code>Is Alternate</code> other than <code>NO</code> or <code>YES</code>. Blank lines are skipped.
ClassMethod Parse(file As %String, Output parsed As %DynamicArray) As %Status
{
	Set parsed = [], sc = $$$OK
	Try {
		Set stream = ##class(%Stream.FileCharacter).%New()
		Set stream.TranslateTable = "UTF8"
		Set stream.LineTerminator = $Char(10)
		Set sc = stream.LinkToFile(file)
		If $$$ISERR(sc) Quit
		If 'stream.Size {
			Set sc = $$$ERROR($$$GeneralError, "BOM.csv is missing or empty at "_file)
			Quit
		}
		Set header = ..Line(stream)
		If header '= ..#HEADER {
			Set sc = $$$ERROR($$$GeneralError, "BOM.csv header "_..Differs(header)_": refusing to load it")
			Quit
		}
		Set columns = $ListFromString(..#COLUMNS), n = 0
		While 'stream.AtEnd {
			Set line = ..Line(stream)
			If line = "" Continue
			Set n = n + 1
			If line [ """" {
				Set sc = $$$ERROR($$$GeneralError, "BOM.csv data row "_n_" holds a quoted field: refusing to load it")
				Quit
			}
			If $Length(line, ",") '= 8 {
				Set sc = $$$ERROR($$$GeneralError, "BOM.csv data row "_n_" has "_$Length(line, ",")_" fields, not 8: refusing to load it")
				Quit
			}
			Set row = {}
			For k = 1:1:8 { Do row.%Set($List(columns, k), $Piece(line, ",", k)) }
			Set alternate = row.isAlternate
			If alternate = "NO" {
				Do row.%Set("isAlternate", 0, "number")
			} ElseIf alternate = "YES" {
				Do row.%Set("isAlternate", 1, "number")
			} Else {
				Set sc = $$$ERROR($$$GeneralError, "BOM.csv data row "_n_" has Is Alternate '"_alternate_"', not NO or YES: refusing to load it")
				Quit
			}
			Do parsed.%Push(row)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Set parsed = []
	Quit sc
}

/// Where <var>header</var> first differs from <parameter>HEADER</parameter>, in words: the field found and the field
/// expected, each cut to 40 characters.
ClassMethod Differs(header As %String) As %String [ Private ]
{
	Set want = ..#HEADER, n = $Length(want, ","), found = $Length(header, ",")
	For k = 1:1:$Select(found > n: found, 1: n) {
		Set a = $Piece(header, ",", k), b = $Piece(want, ",", k)
		If k > found Quit
		If a '= b Quit
	}
	If k > found Quit "has "_found_" fields: field "_k_" '"_b_"' is missing"
	If k > n Quit "has "_found_" fields, not "_n_": field "_k_" is '"_$Extract(a, 1, 40)_"'"
	Quit "field "_k_" is '"_$Extract(a, 1, 40)_"', expected '"_b_"'"
}

/// One line of the stream without its line end, so a CRLF file reads as an LF one.
ClassMethod Line(stream As %Stream.FileCharacter) As %String [ Private ]
{
	Set line = stream.ReadLine()
	If $Extract(line, *) = $Char(13) Set line = $Extract(line, 1, * - 1)
	Quit line
}

/// The rows <code>SC_Data.BOM</code> holds.
ClassMethod Held() As %Integer
{
	&sql(SELECT COUNT(*) INTO :held FROM SC_Data.BOM)
	If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, "counting SC_Data.BOM")
	Quit held
}

}
