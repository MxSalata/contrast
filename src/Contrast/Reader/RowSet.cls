/// <p><b>In short.</b> Rows held in memory that answer <code>%Next()</code>, <code>%GetData(n)</code> and
/// <code>%SQLCODE</code> like a <class>%SQL.StatementResult</class>: what <class>Contrast.Reader.Snapshot</class>
/// gives back once it has kept the rows a name asks for.</p>
Class Contrast.Reader.RowSet Extends %RegisteredObject
{

/// Always 0: a row set is made only from statements that ended without an error.
Property %SQLCODE As %Integer [ InitialExpression = 0 ];

/// The rows, <code>rows(row, column)</code>, each value as SQL gave it.
Property rows As %String [ MultiDimensional, Private ];

/// How many rows there are.
Property count As %Integer [ InitialExpression = 0, Private ];

/// The row <method>%GetData</method> reads: 0 before the first <method>%Next</method>.
Property cursor As %Integer [ InitialExpression = 0, Private ];

/// Adds one row, its values in column order.
Method Add(values...)
{
	Set ..count = ..count + 1
	For column = 1:1:$Get(values) {
		Set ..rows(..count, column) = $Get(values(column))
	}
}

/// Moves to the next row; 0 once there is none.
Method %Next(ByRef sc As %Status) As %Integer
{
	Set sc = $$$OK
	If ..cursor >= ..count Quit 0
	Set ..cursor = ..cursor + 1
	Quit 1
}

/// The value of column <var>column</var> of the current row.
Method %GetData(column As %Integer) As %String
{
	Quit $Get(..rows(..cursor, column))
}

/// How many rows the set holds.
Method Count() As %Integer
{
	Quit ..count
}

}
