# Adventure Works — Data Warehouse, ETL & OLAP with the Microsoft BI Stack

End-to-end business intelligence pipeline on the Microsoft **Adventure Works** sample: from transactional orders to a star-schema data warehouse, a multidimensional cube and a sales report.

**Stack:** SQL Server · T-SQL · SQL Server Integration Services (SSIS) · SQL Server Analysis Services (SSAS, multidimensional) · MDX · SQL Server Reporting Services (SSRS) · Visual Studio SSDT · PowerShell

## Architecture

```mermaid
flowchart LR
    A[(AdventureWorks2017<br/>OLTP)] --> C
    B[(AdventureWorksDW2017)] --> C[SSIS packages]
    F[14 currency<br/>flat files] --> C
    C --> D[(sample_dwh<br/>star schema<br/>SCD type 2 customers)]
    B --> E[SSAS cube<br/>InternetSalesCube]
    E --> G[MDX queries]
    E --> H[SSRS report<br/>Internet sales by year]
```

## What's inside

| Lab | Files | Highlights |
|---|---|---|
| 0. Setup | `Restore.ps1`, `backups/` | Restores the two Microsoft sample databases without touching existing ones |
| 1. Transactional sales & currencies | `sql/Lab1_TransactionalSales.sql`, `SSDT/Integration/Lab1_*.dtsx` | SSIS **Foreach Loop** over 14 tab-delimited currency files, single-file and batch loads, validation of imported rows |
| 2. Data warehouse & ETL | `sql/01_schema.sql`, `sql/02_etl.sql`, `SSDT/Integration/load_by_SSIS.dtsx`, `SCD_Customers.dtsx` | Star schema (Customers, Products, Dates, InternetSales, FactCurrencyRate) · SSIS load sequence · **Slowly Changing Dimension**: type 1 and type 2 attributes, `ValidFrom` / `ValidTo` / `CurrentFlag`, deleted-customer handling via Lookup · load lock and transactional T-SQL procedures |
| 3. OLAP & reporting | `SSDT/Analysis/`, `olap/`, `SSDT/Reporting/` | Data source view, Customer / Date / Geography / Product dimensions, **InternetSalesCube** · MDX queries · SSRS report on a shared cube data source |
| Automation & tests | `Run-Labs.ps1`, `Validate.ps1`, `Test-History.ps1`, `sql/03`–`07` | One-command build, reconciliation checks, SCD history tests on isolated copies |

## Results

**Warehouse load** (`results/Audit.txt`):

| Customers | Products | Dates | Internet sales lines | Currency rates | Rejected rates |
|---|---|---|---|---|---|
| 18,484 | 397 | 3,652 | 60,398 | 13,532 | 0 |

- **Reconciliation:** all 60,398 sales lines and 13,532 currency rates match the source (total sales 29.36 M).
- **SCD test** (`results/SCD_SQL.txt`): a type 1 change, a type 2 change and a deletion are all handled correctly. The old version is closed (`ValidTo` set, `CurrentFlag = 0`) and a new current row is created, then the test changes are rolled back.
- **Cube vs SQL** (`results/mdx.txt`): sales, quantities and discounts per year from the MDX query match SQL for all 5 years.

<p align="center">
  <img src="results/DSV.png" width="49%"/>
  <img src="results/Warehouse.png" width="49%"/>
</p>
<p align="center"><em>Left: star schema in the SSAS data source view. Right: SSIS warehouse load sequence.</em></p>

<details>
<summary>More screenshots</summary>

| | |
|---|---|
| SCD package | <img src="results/SCD.png" width="420"/> |
| Currency Foreach Loop | <img src="results/Loop.png" width="420"/> |
| SSRS report design | <img src="results/Report.png" width="420"/> |

The rendered report is in [`results/InternetSales.pdf`](results/InternetSales.pdf).
</details>

## How to run

**Requirements (Windows):** SQL Server (Developer edition), SSIS, SSAS multidimensional (instance `SSAS2022`), SSRS, `sqlcmd`, and Visual Studio 2022 with the SSIS, SSAS and SSRS extensions.

1. Download `AdventureWorks2017.bak` and `AdventureWorksDW2017.bak` from [Microsoft](https://learn.microsoft.com/sql/samples/adventureworks-install-configure) into `backups/`.
2. From PowerShell in the repo folder:
   ```powershell
   .\Relocate.ps1                                         # adapt flat-file paths to this folder
   .\Restore.ps1 -BackupDir (Resolve-Path .\backups).Path
   .\Run-Labs.ps1 -Publish    # schema, SSIS loads, checks, SCD tests, cube, report
   ```
3. Open `SSDT/MiniProjetBIA.sln` in Visual Studio to explore the packages, the cube and the report.

Instance names, the SSAS service account and the time zone used for SCD dates (Morocco) are set in the scripts; see [`docs/RUNBOOK_fr.md`](docs/RUNBOOK_fr.md) to adapt them.

> The report and runbook are in French.

## Team

Academic project — *Business Intelligence (Advanced)*, Université Internationale de Rabat, 5th year AI & Big Data, 2026–2027.

- Oualid FAZOUANE
- Abderahmane ZATRI
- Hamza ZIOUINE
- Mehdi GUELLIDA
- **Yahya ABOU EL AZIZ**

Data: [Microsoft Adventure Works sample databases](https://learn.microsoft.com/sql/samples/adventureworks-install-configure).
