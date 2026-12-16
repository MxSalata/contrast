# A supplier report in Power BI Desktop

Contrast's board tells Sam which orders can be packed today and which shipment would change that. This page is about the next question: whom to call. Sam picks a supplier, sees its outstanding shipments and which of them are overdue, and decides whom to call first.

The report reads two SQL views that Contrast keeps in the instance, through the instance's SQL port, signed in as an account that may read those two views and no other table or view of Supply Chain Orchestrator or of Contrast. The views are worked out on every read from Supply Chain Orchestrator's supply shipments and suppliers and from the board's own planning date, so a refresh shows what the board shows at that moment.

Two words keep their meaning everywhere on this page and in the views:

- **Outstanding:** a supply shipment on its way and not received. The data gives it the status `Shipped`, and the board has not recorded a receipt of it. These are the undelivered shipments the board plans with.
- **Overdue:** an outstanding shipment whose promised date, the date the supplier committed to deliver, is before the planning date. Overdue is reckoned against the board's planning date, Fri 11 Dec 2026 on the contest's data, never against the reader's clock or the server's. Overdue here is always past the promised date, whatever `CONTRAST_OVERDUE_BASIS` says.

## The report as built

The report, [`contrast-suppliers.pbix`](report/contrast-suppliers.pbix), answers Sam's question on one page, "Whom to call": pick a supplier, see its outstanding shipments with the overdue ones in red, and read whom to call first under **Call first**: "Call Cocoa Ridge Chocolatiers first: 440 packs of CANDY CANES (12 CT), short on the board today, are 2 days overdue."

Under the card the page gives its rule: "The supplier with the most packs of an item the board is short of today on overdue shipments; then the most overdue shipments; then the most days overdue." The card weighs every supplier, so it reads the same whichever supplier is picked.

![The report's page with Cocoa Ridge Chocolatiers picked: the card under Call first names Cocoa Ridge Chocolatiers, and the table lists the supplier's outstanding shipment lines with the overdue ones in red, the 440 packs of candy canes among them](report/report-cocoa-ridge.png)

![The same page with Golden Oven Bakery picked: the table lists that supplier's outstanding shipment lines, the four overdue ones in red, and the card still names Cocoa Ridge Chocolatiers](report/report-golden-oven.png)

![The model view: the two views, Suppliers and OutstandingShipments, related one to many](report/report-model.png)

![The query of Suppliers in the Advanced Editor: the InterSystems Health Insight source at 127.0.0.1, port 1972, namespace SC, then the schema Contrast_Report and its view Suppliers](report/report-source.png)

[A recording of 30 seconds](report/report-30s.mp4) shows the query's source, the page with every supplier, Cocoa Ridge Chocolatiers picked, and a refresh.

The file opens only in Power BI Desktop on Windows. To open it, install the ODBC driver named under [What you need](#what-you-need), start Contrast with the report's Compose file as [below](#start-contrast-with-the-sql-port), and open the file. Power BI Desktop asks how to sign in as soon as the file loads, before any refresh: choose **Basic**, the user name `contrast_report` and the password you put in your own `.env`, then **Connect**. Until you sign in the page is empty, because the file holds no rows. **Home**, **Refresh** reads the views again. The file reads `127.0.0.1`, port `1972`, namespace `SC`, as this page sets them up, in DirectQuery: it holds no rows of the data and no password. Opening and signing in can take a few minutes on a small or busy machine; a refresh takes under half a minute.

If the file shows "Cannot load model" or "Access Denied" without asking you to sign in, Power BI Desktop is using a sign-in saved from an earlier start with another password. Clear it: **File**, **Options and settings**, **Data source settings**, select `127.0.0.1;1972;SC`, **Clear Permissions**; then open the file again and sign in. These are Power BI Desktop's usual menus for a saved sign-in; the exact clicks were not tried on the tested machine.

## What you need

- A Windows machine with **Power BI Desktop**, free from Microsoft; the report was tested with Power BI Desktop 2.160 on Windows Server 2025 (<https://www.microsoft.com/power-platform/products/power-bi/desktop>). Its built-in connector **InterSystems Health Insight** reads tables and views of an InterSystems instance; InterSystems describes it for Supply Chain Orchestrator at <https://docs.intersystems.com/supplychain20261/csp/docbook/DocBook.UI.Page.cls?KEY=APOWER>.
- The **InterSystems IRIS ODBC driver for Windows x64**, which that connector needs. InterSystems' community distribution offers it at <https://github.com/intersystems-community/iris-driver-distribution/tree/main/ODBC/windows> as `ODBC-2026.2.0.221.0-win_x64.exe`, on a courtesy basis. Install it; no data source needs to be set up.
- Contrast started with the report's Compose file, below, on the same machine (Docker Desktop) or on one the Windows machine can reach.

## Start Contrast with the SQL port

The default start publishes only the web port. The report's own Compose file, `docker-compose.report.yml`, is added with a second `-f` and does two things: it publishes the instance's SQL port, and it passes the instance the password of the report's read-only account. Nothing changes for a start without it.

Put a password of your own for the account in `.env` beside `docker-compose.yml` (the file stays on your machine and is never committed):

```text
CONTRAST_REPORT_PASSWORD=choose-a-long-password-here
```

Then start Contrast with both files:

```shell
docker compose -f docker-compose.yml -f docker-compose.report.yml up -d --wait
```

The SQL port is published on `127.0.0.1:1972`, so only programs on the same machine reach it. `CONTRAST_SQL_PORT` changes the port and `CONTRAST_SQL_BIND_ADDRESS` the address ([settings](SETTINGS.md#the-sql-port-for-an-external-report)). The port also answers the instance's other accounts, so publish it on another address only on a network you trust; from another machine, an SSH tunnel to `127.0.0.1:1972` is the safer way.

## The account

At every start the instance reads `CONTRAST_REPORT_PASSWORD`:

- with a password, it makes or updates the IRIS user `contrast_report` with the role `Contrast_ReportRole`. The role may read the views `Contrast_Report.OutstandingShipments` and `Contrast_Report.Suppliers` and no other table or view of Supply Chain Orchestrator or of Contrast: no insert, update or delete, no stored procedure. Like every IRIS user it can read the instance's SQL catalogue (`INFORMATION_SCHEMA`) and load diagnostics (`%SQL_Diag`), and on the web port the Management Portal's home page and the names of the analytics cubes;
- with no password, there is no such account, and one an earlier start made is removed. There is no default password.

A plain `docker compose up -d --wait` afterwards starts without the report's file: the SQL port is no longer published and the account is removed. The public demo never starts with the report's file, and in demo mode the instance makes no report account whatever the setting says.

## Connect

In Power BI Desktop:

1. **Home**, **Get data**, **More...**; search for `InterSystems`, choose **InterSystems Health Insight**, **Connect**.
2. Give the host `127.0.0.1`, the port `1972` (or your `CONTRAST_SQL_PORT`) and the namespace `SC`; leave the rest as it is, and **OK**.
3. When it asks how to sign in, choose **Basic**: user name `contrast_report`, and the password you put in `.env`.
4. In the **Navigator**, under **Tables**, schema `Contrast_Report`, tick `OutstandingShipments` and `Suppliers`, then **Load**. **Import** keeps a copy of the rows in the report file; **DirectQuery** reads them from the instance each time.
5. In the model view, relate `Suppliers.supplierId` (one) to `OutstandingShipments.supplierId` (many).

These steps follow InterSystems' page for the connector.

**To refresh:** **Home**, **Refresh**. The views are worked out again on that read: a receipt recorded on the board since the last refresh takes that shipment out of the outstanding ones. The Community Edition of the product allows 8 connections in all; close Power BI Desktop when you are done.

## The two views

`Contrast_Report.OutstandingShipments`: one row per line of each outstanding shipment.

| Column | What it holds |
|---|---|
| `supplierId`, `supplierName` | The shipment's supplier, its id and its name in the supplier records |
| `shipmentId` | The supply shipment's id |
| `lineNumber` | The line's number within the shipment |
| `itemId`, `itemName` | The item on the line, its id and its name in the product records |
| `quantity` | The quantity shipped on the line, in the item's own unit (packs, for candy canes) |
| `promisedDate` | The date the supplier committed to deliver |
| `expectedDate` | The date the shipment is expected |
| `planningDate` | The board's planning date, the same on every row |
| `overdue` | 1 when the promised date is before the planning date, else 0 |
| `daysOverdue` | The whole days from the promised date to the planning date when overdue, else 0 |
| `itemShortToday` | 1 when the board has an open shortage of the item today, else 0 |

`Contrast_Report.Suppliers`: one row per supplier in the supplier records, a supplier with nothing outstanding included.

| Column | What it holds |
|---|---|
| `supplierId`, `supplierName` | The supplier's id and name |
| `primaryContact`, `primaryPhone` | The contact person and telephone number the supplier records hold; the contest's data leaves both empty |
| `outstandingShipments` | Its outstanding shipments |
| `overdueShipments` | How many of them are overdue |
| `shortItemPacksOutstanding` | The quantity of items the board is short of today on its outstanding shipments |
| `shortItemPacksOverdue` | The part of that quantity on overdue shipments |
| `earliestPromisedDate` | The earliest promised date among its outstanding shipments; empty when none is outstanding |
| `mostDaysOverdue` | The most days any of its outstanding shipments is overdue; 0 when none is |
| `planningDate` | The board's planning date, the same on every row |

The flags are whole numbers rather than true and false, because a DirectQuery report reads a boolean column badly.

## One result to check

On a first start, before any receipt is recorded on the board, pick **Cocoa Ridge Chocolatiers** (`SUP-0003`). The page's table lists the supplier's outstanding shipments line by line:

- 33 lines of 20 shipments; the 16 lines of its 8 overdue shipments are red;
- the Total row reads 9,350 packs, 41 days overdue, 16 overdue and 4 short today;
- the 440 packs of candy canes are the red line promised Wed 9 Dec 2026, 2 days overdue, short today 1: the shipment the board's shortage view names second, after today's 117 packs, as "If Cocoa Ridge Chocolatiers' 440 packs of candy canes, 2 days late, are received".

The supplier's own figures are in the view `Suppliers`, which **Transform data** (or the Data view) shows, not on the page: 20 outstanding shipments, 8 of them overdue; 1,001 packs of candy canes outstanding, the item the board is short of today, 440 of them overdue; its earliest promised date Thu 3 Dec 2026, and 8 days overdue at most.

Of the ten outstanding shipments that carry candy canes, that is the only overdue one. Prairie Crunch Snacks' 117 packs, the shipment the judges' route receives at step 7, is expected on Fri 11 Dec 2026: outstanding, and not overdue.

Without Windows, the same figures come from one query in the Management Portal's SQL page. Print the password of `SuperUser` from the repository's folder:

```shell
docker compose exec contrast cat /durable/contrast/admin-password.txt
```

Open <http://localhost:8080/csp/sys/exp/%25CSP.UI.Portal.SQL.Home.zen?$NAMESPACE=SC>, sign in as `SuperUser` with that password, paste this into the box under **Execute Query** and press **Execute**:

```sql
SELECT supplierName, outstandingShipments, overdueShipments, shortItemPacksOverdue FROM Contrast_Report.Suppliers WHERE supplierId = 'SUP-0003'
```

On a first start it returns one row: `Cocoa Ridge Chocolatiers`, `20`, `8` and `440`. The query needs neither the report's Compose file nor its account: the two views come with every start.
