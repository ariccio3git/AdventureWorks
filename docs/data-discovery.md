# Source Data Discovery: AdventureWorksDW2025

Phase 1 discovery ahead of the **Executive Overview** report. All queries were read-only against `AdventureWorksDW2025` (build `17.0.1000.3`).

**Evidence labels:** **[V]** verified by query · **[I]** inference from verified facts · **[A]** assumption, not tested · **[R]** recommendation. Unlabeled table content is verified, except *Purpose*, *Domain* and classification, which are interpretations of names and data.

## 1. Executive summary

- **[V]** The warehouse has 31 user tables and 5 views. The core of an executive view is two sales facts (internet and reseller) with shared date, product, promotion, currency and territory dimensions.
- **[V]** Sales dates differ by channel: internet runs to **2014-01-28**, reseller to **2013-11-29**. January 2014 internet sales contain only accessories and clothing, with no bikes.
- **[V]** Gross margin differs sharply by channel (sales less standard product cost): internet about **41%**, reseller about **0.6%** over all years and **negative in 2013**.
- **[V]** Core sales data is internally consistent: no null measures, no orphaned declared keys, and line arithmetic reconciles.
- **[V]** Quotas cover reseller sales reps only and end at Q3 2013. Finance budget data ends in November 2011.
- **[V]** `DimDate.FiscalYear` is inconsistent: its naming convention changes on 2011-01-01 (§4). Do not use it as supplied.
- **[R]** Candidate As Of Date: **2013-11-30**, the latest month-end where both channels are complete. Since adopted; see [architecture.md](architecture.md).

## 2. Database inventory

### Tables

| Table (`dbo`) | Rows | Class | Purpose | Domain |
|---|---:|---|---|---|
| FactInternetSales | 60,398 | Fact | Online sales order lines | Sales |
| FactResellerSales | 60,855 | Fact | Reseller sales order lines | Sales |
| FactInternetSalesReason | 64,515 | Bridge | Reasons attached to internet order lines | Sales |
| FactSalesQuota | 163 | Fact | Sales rep quotas | Sales |
| FactProductInventory | 776,286 | Fact | Daily product stock | Operations |
| FactFinance | 39,409 | Fact | Financial amounts by account | Finance |
| FactCurrencyRate | 14,264 | Fact | Daily exchange rates | Finance |
| FactCallCenter | 120 | Fact | Call center activity by shift | Service |
| FactSurveyResponse | 2,727 | Fact | Customer survey responses | Marketing |
| FactAdditionalInternationalProductDescription | 1,911 | Other (translations) | Product descriptions by culture | Product |
| NewFactCurrencyRate | 50 | Other (staging-like) | Unkeyed rate rows; `DateKey` null on all 50 | Finance |
| DimDate | 3,652 | Dimension | Calendar and fiscal dates | Shared |
| DimProduct | 606 | Dimension | Products and components, with versions | Product |
| DimProductSubcategory | 37 | Dimension | Product subcategories | Product |
| DimProductCategory | 4 | Dimension | Product categories | Product |
| DimCustomer | 18,484 | Dimension | Individual online customers | Customer |
| DimReseller | 701 | Dimension | Reseller businesses | Customer |
| DimGeography | 655 | Dimension | City and postal locations | Shared |
| DimSalesTerritory | 11 | Dimension | Sales territories | Sales |
| DimPromotion | 16 | Dimension | Promotions and discounts | Sales |
| DimCurrency | 105 | Dimension | Currencies | Finance |
| DimSalesReason | 10 | Dimension | Purchase reasons | Sales |
| DimEmployee | 296 | Dimension | Employees, including sales reps | HR / Sales |
| DimAccount | 99 | Dimension | Chart of accounts | Finance |
| DimOrganization | 14 | Dimension | Legal and reporting organizations | Finance |
| DimDepartmentGroup | 7 | Dimension | Department groups | Finance |
| DimScenario | 3 | Dimension | Finance scenarios | Finance |
| ProspectiveBuyer | 2,059 | Other | Marketing prospect list | Marketing |
| AdventureWorksDWBuildVersion | 1 | Other (system) | Build version | System |
| DatabaseLog | 96 | Other (system) | DDL log | System |
| sysdiagrams | 9 | Other (system) | SSMS diagrams | System |

### Views

| View | Purpose **[I]** |
|---|---|
| vDMPrep | Data mining preparation over internet sales |
| vAssocSeqOrders, vAssocSeqLineItems | Basket analysis inputs, filtered to source `FiscalYear` 2013 (July 2013–June 2014, which is FY2014 under the approved naming) |
| vTargetMail | Customer attributes with a bike-buyer flag |
| vTimeSeries | Monthly model and region series for forecasting |

**[R]** Do not use these views for reporting; they serve data mining samples.

## 3. Fact table analysis

| Fact | Business process | Grain | Key | Dimensions (foreign keys) | Date columns |
|---|---|---|---|---|---|
| FactInternetSales | Online selling | Order line | PK `SalesOrderNumber, SalesOrderLineNumber` | Product, Customer, Promotion, Currency, SalesTerritory, Date ×3 | Order, Due, Ship (key and datetime) |
| FactResellerSales | Reseller selling | Order line | PK `SalesOrderNumber, SalesOrderLineNumber` | Product, Reseller, Employee, Promotion, Currency, SalesTerritory, Date ×3 | Order, Due, Ship (key and datetime) |
| FactInternetSalesReason | Purchase attribution | Order line × reason | PK order, line, `SalesReasonKey` | SalesReason; parent is FactInternetSales | None |
| FactSalesQuota | Quota setting | Employee × quota date (quarterly) | PK `SalesQuotaKey`; candidate `EmployeeKey, DateKey` | Employee, Date | `DateKey`, `Date`, `CalendarYear`, `CalendarQuarter` |
| FactProductInventory | Stock tracking | Product × day | PK `ProductKey, DateKey` | Product, Date | `DateKey`, `MovementDate` |
| FactFinance | General ledger reporting | Date × organization × department × scenario × account | No PK; `FinanceKey` and the five-column combination are both unique | Date, Organization, DepartmentGroup, Scenario, Account | `DateKey`, `Date` |
| FactCurrencyRate | Exchange rates | Currency × day | PK `CurrencyKey, DateKey` | Currency, Date | `DateKey`, `Date` |
| FactCallCenter | Support operations | Date × shift | PK `FactCallCenterID`; unique `DateKey, Shift` | Date | `DateKey`, `Date` |
| FactSurveyResponse | Customer feedback | One response | PK `SurveyResponseKey` | Customer, Date; category and subcategory undeclared | `DateKey`, `Date` |

### Measures and additivity

Additivity classes are **[I]** from column meaning.

| Fact | Additive | Semi-additive (not across time) | Non-additive |
|---|---|---|---|
| Both sales facts | `OrderQuantity`, `ExtendedAmount`, `DiscountAmount`, `TotalProductCost`, `SalesAmount`, `TaxAmt`, `Freight` | — | `UnitPrice`, `UnitPriceDiscountPct`, `ProductStandardCost` |
| FactSalesQuota | `SalesAmountQuota` (across reps and quarters) | — | — |
| FactProductInventory | `UnitsIn`, `UnitsOut` | `UnitsBalance` | `UnitCost` |
| FactFinance | `Amount` for flow accounts, within one scenario | `Amount` for balance accounts (assets, liabilities, balances) | Mixed units and currency; account `Operator` governs rollup |
| FactCurrencyRate | — | — | `AverageRate`, `EndOfDayRate` |
| FactCallCenter | `Calls`, `Orders`, `IssuesRaised`, `AutomaticResponses` | Operator headcounts | `AverageTimePerIssue`, `ServiceGrade` |
| FactSurveyResponse | Response count only | — | — |

**[V]** In both sales facts: `ExtendedAmount = OrderQuantity × UnitPrice`, `SalesAmount = ExtendedAmount − DiscountAmount`, and `TotalProductCost = OrderQuantity × ProductStandardCost` (0.01 tolerance, no exceptions). Tax and freight are held separately from `SalesAmount`.

## 4. Dimension analysis

| Dimension | Grain | Primary key | Business key | Key attributes | Hierarchies **[I]** | History |
|---|---|---|---|---|---|---|
| DimDate | Day | `DateKey` | `FullDateAlternateKey` | Month, quarter, semester, year (calendar and fiscal) | Year › Quarter › Month › Day, both calendars | Static |
| DimProduct | Product version | `ProductKey` | `ProductAlternateKey` + `StartDate` | Name, model, color, size, line, class, list price, standard cost | Category › Subcategory › Model › Product | Type 2 (504 products, 606 rows, 77 with several versions); dates defective, see §7 |
| DimProductSubcategory / Category | Subcategory / category | Surrogate key | Alternate key | Names | Parents of product | None |
| DimCustomer | Customer | `CustomerKey` | `CustomerAlternateKey` | Demographics, income, education, occupation, first purchase date | Via geography | No history columns |
| DimReseller | Reseller | `ResellerKey` | `ResellerAlternateKey` | Name, business type, size, product line | Business type › Reseller | No history columns |
| DimGeography | City and postal code | `GeographyKey` | City + state + country + postal (unique in data) | City, state, country | Country › State › City › Postal | None |
| DimSalesTerritory | Region | `SalesTerritoryKey` | `SalesTerritoryAlternateKey` | Region, country, group | Group › Country › Region | None; key 11 is an unused `NA` member |
| DimEmployee | Employee version | `EmployeeKey` | National ID (not unique) | Name, title, department, sales flag | Parent-child manager | Type 2 for 5 people, via `Status`, `StartDate`, `EndDate` |
| DimPromotion | Promotion | `PromotionKey` | `PromotionAlternateKey` | Type, category, discount % | Category › Type › Promotion | Effective dates |
| DimCurrency | Currency | `CurrencyKey` | `CurrencyAlternateKey` | Name | — | None |
| DimSalesReason | Reason | `SalesReasonKey` | `SalesReasonAlternateKey` | Name, reason type | Type › Reason | None |
| DimAccount | Account | `AccountKey` | `AccountCodeAlternateKey` | Description, type, operator, value type | Parent-child | None |
| DimOrganization | Organization | `OrganizationKey` | None identified | Name, ownership %, currency | Parent-child | None |
| DimDepartmentGroup | Group | `DepartmentGroupKey` | None identified | Name | Parent-child | None |
| DimScenario | Scenario | `ScenarioKey` | None identified | Name | — | None |

- **[R]** Keep personal fields (national ID, login, email, phone, address, birth date) out of the semantic model unless a requirement needs them.

### Fiscal calendar

*Corrected: an earlier version of this document stated that `FiscalYear` is named for the ending year throughout. That was a misreading of the profiling output.*

**[V]** Checked on all 3,652 `DimDate` rows (query A16):

| Attribute and date range | Result |
|---|---|
| `FiscalQuarter`, `FiscalSemester`, all dates | Consistent with a July start on every row |
| `FiscalYear`, 2005-01-01 to 2010-12-31 | Named for the **ending** year (July 2009 = 2010) |
| `FiscalYear`, 2011-01-01 to 2014-12-31 | Named for the **starting** year (July 2013 = 2013) |

- **[V]** 1,461 rows (all of 2011–2014) differ from ending-year naming.
- **[V]** Source label 2010 covers July 2009–June 2010 and also January–June 2011. Label 2011 covers July–December 2010 and July 2011–June 2012. Grouping by this column therefore mixes separate periods.
- **Approved convention:** fiscal years are named for the **ending** year. July 2013–June 2014 is **FY2014**, and 2013-11-30 is **FY2014 Q2 P05**.
- **[R]** Derive fiscal year, quarter and period from the date in the reporting layer. Leave the source data unchanged.

## 5. Relationship findings

### Declared **[V]**

All 44 foreign keys are enabled and trusted, so SQL Server guarantees no orphans for them. The fact relationships are listed in §3. Dimension-to-dimension:

- Product → Subcategory → Category
- Customer → Geography; Reseller → Geography; Geography → SalesTerritory
- Employee → SalesTerritory; Organization → Currency
- Self-referencing parents: Account, DepartmentGroup, Employee, Organization

### Logical, not declared

| Relationship | Status |
|---|---|
| FactSurveyResponse → DimProductCategory, DimProductSubcategory | **[V]** no orphans |
| FactAdditionalInternationalProductDescription → DimProduct | **[V]** no orphans |
| NewFactCurrencyRate → DimCurrency, DimDate | **[I]** by column name; `DateKey` is unpopulated |
| ProspectiveBuyer → DimGeography | **[I]** by city, state and postal text; not tested |

### Shared dimensions

| Dimension | Internet | Reseller | Quota | Inventory | Finance |
|---|:-:|:-:|:-:|:-:|:-:|
| Date | ✓ | ✓ | ✓ | ✓ | ✓ |
| Product | ✓ | ✓ | | ✓ | |
| SalesTerritory | ✓ | ✓ | | | |
| Promotion, Currency | ✓ | ✓ | | | |
| Employee | | ✓ | ✓ | | |

### Modeling cautions

- **[V]** Fact `SalesTerritoryKey` matches the customer's or reseller's geography on every line.
- **[V]** It differs from the sales rep's territory on 25,268 reseller lines. **[R]** Analyze sales by the fact's territory, not the employee's.
- **[R]** Geography and territory create two paths to the same dimension. Resolve this in model design.
- **[V]** Sales reasons are many-to-many: 10,078 internet lines have several reasons and 6,429 have none. Summing by reason double counts.

## 6. Date coverage

### By fact **[V]**

| Fact (date) | First | Last | Notes |
|---|---|---|---|
| Internet sales (order) | 2010-12-29 | 2014-01-28 | 1,124 of 1,127 days; every month present |
| Internet sales (ship) | 2011-01-05 | 2014-02-04 | |
| Reseller sales (order) | 2010-12-29 | 2013-11-29 | 40 order dates over 33 months |
| Reseller sales (ship) | 2011-01-05 | 2013-12-06 | |
| Sales quota | 2010-12-29 | 2013-09-29 | 12 quarterly dates |
| Finance, actual | 2010-12-29 | 2013-12-28 | February, April and June 2011 absent |
| Finance, budget | 2010-12-29 | 2011-11-29 | |
| Inventory | 2010-12-28 | 2014-06-30 | Every product, every day |
| Currency rate | 2010-12-29 | 2014-02-28 | |
| Survey | 2012-02-29 | 2012-04-27 | 3 months |
| Call center | 2014-05-01 | 2014-05-30 | 30 days |

**DimDate [V]:** 2005-01-01 to 2014-12-31, one row per day with no gaps. It extends well beyond the transactions, so reports must not treat its last date as current.

### Partial periods **[V]**

- December 2010: 3 days of internet sales and one reseller order date.
- January 2014: internet only, to the 28th. Sales are 45,695 against 1,874,360 in December 2013.
- December 2013: internet only.
- Complete calendar years for both channels: 2011 and 2012. Calendar 2013 lacks reseller December.

### Internet versus reseller ending dates

- **[V]** Reseller orders post on one or two dates per month, almost always at month-end. Internet orders post daily.
- **[V]** There are no reseller rows after 2013-11-29, although reseller ship dates continue to 2013-12-06.
- **[V]** January 2014 internet orders are accessories (1,577 lines) and clothing (393 lines) only.
- **[I]** December 2013 reseller data was not captured when the sample was cut, rather than there being no sales. January 2014 looks like an incomplete extract. The source does not document the reason.

### Date shifting artifact

- **[V]** Reseller sales have no February, April or June 2011 order dates; March, May, July and August 2011 carry batches dated the 1st.
- **[V]** Finance has the same three missing months, with rows dated March 1, May 1, July 1 and August 1.
- **[V]** Quotas have two rows per rep labeled 2011 Q3 (2011-07-01 and 2011-09-29) and none labeled Q2.
- **[I]** Sample dates were re-based, pushing some month-end records into the following month. This distorts **2011 monthly and quarterly** views. It does not affect 2012 or 2013 in the same way.

### Candidate As Of Dates (not finalized)

| Candidate | Advantages | Limitations |
|---|---|---|
| **2013-11-30** (suggested) | Both channels complete for the month; current and prior year-to-date comparable | Omits December 2013 internet sales; no Q4 2013 quota |
| 2013-09-30 | Complete quarter with quota; end of FY2014 Q1 | Drops October and November |
| 2013-06-30 | Complete fiscal year FY2013, with quotas | Five months older than the latest common data |
| 2013-12-31 | Full calendar year; matches finance actuals | No reseller December, so totals and trends appear to collapse |
| 2014-01-28 | Latest transaction date | Internet only, no bikes; badly misleading for "today" |

**[R]** Use 2013-11-30, derived from data (last month-end covered by both sales facts) in one central place instead of typed into measures. A simple `MIN` of the two latest order dates gives 2013-11-29, so the rule needs month-end logic.

## 7. Data quality findings

### Checks that passed **[V]**

- No duplicate keys: declared primary and unique indexes enforce them, and FactFinance and quota candidate keys were tested.
- No orphaned declared foreign keys.
- No null sales measures; `OrderDateKey` agrees with `OrderDate`; no ship date precedes its order date.
- Each sales order has one date, customer or reseller, territory, currency and (reseller) employee.
- No order numbers shared between channels.
- Every customer has a purchase, and `DateFirstPurchase` matches the first order.
- Fact standard cost matches the keyed product version.
- Inventory balances roll forward correctly from day to day, with no date gaps.

### Issues

| # | Finding **[V]** | Assessment **[I]** | Reporting impact |
|---|---|---|---|
| 1 | 200 historical product versions have `EndDate` earlier than `StartDate`; many sales lines fall outside their version's date range (internet 28,232; reseller 48,954) | Defect, probably from partial date re-basing | Join on `ProductKey` only; never look up versions by date |
| 2 | `CurrentFlag` is true on all 296 employee rows, including 6 historical ones | Defect | Use `Status = 'Current'` to identify current rows |
| 3 | 3,319 inventory rows have negative `UnitsBalance` (115 products, minimum −494, up to 2014-01-28) | Defect or unmodeled backorders | Inventory KPIs need a rule first |
| 4 | Month and quarter displacement in 2011 (§6) | Sample artifact | Caveat 2011 monthly trends |
| 5 | FactFinance has extra, very small postings on 2011-12-28 and 2012-12-27 | Unclear | Aggregate finance by month |
| 6 | Only 17 inventory rows show movement after 2014-01-28 | Balances carried forward | Do not read June 2014 as current stock |
| 7 | `NewFactCurrencyRate.DateKey` is null on all rows | Leftover staging table | Exclude |
| 8 | `DimDate.FiscalYear` changes naming convention on 2011-01-01 (§4) | Defect | Derive fiscal attributes from the date |

### Characteristics that are not defects

| Characteristic **[V]** | Why it matters |
|---|---|
| 36% of reseller lines (21,829) sell below standard cost; 20,022 of them have no discount | Margin is real in the data. **[I]** Reseller pricing sits below standard cost; confirm before presenting it |
| Internet lines per order average 1.00 (2011), 1.04 (2012), 2.48 (2013) | Order composition changed, so order counts and average order value are not comparable across years. Internet order growth **requires further investigation** and must not be read as equivalent underlying business growth |
| 209 products have no subcategory (all non-finished goods) | None of them appear in sales |
| 66 of 701 resellers have no sales | Define "reseller count" explicitly |
| Internet `UnitPrice` equals product `ListPrice` on every line, in all six currencies | **[I]** Amounts are already in one currency (likely USD). `CurrencyKey` records the transaction currency. Do not apply exchange rates without confirming |

### Margin and sales by channel and year **[V]**

| Calendar year | Internet sales | Internet margin | Reseller sales | Reseller margin |
|---|---:|---:|---:|---:|
| 2011 | 7.08M | 2.84M | 18.19M | 0.03M |
| 2012 | 5.84M | 2.43M | 28.19M | 0.92M |
| 2013 | 16.35M | 6.77M | 33.57M (to November) | −0.49M |

## 8. Executive reporting capabilities

| Area | Status | Basis and caveats |
|---|---|---|
| Sales and revenue | **Supported** | `SalesAmount` in both facts. Which figure counts as "revenue" is a business decision |
| Gross profit and margin | **Supported** | Standard cost basis only; reseller margin needs context |
| Quotas and targets | **Partially supported** | Reseller reps only, quarterly, to Q3 2013; no internet or product targets |
| Orders and volume | **Supported** | Distinct order numbers and quantity; see comparability caveats |
| Customers | **Partially supported** | Rich online customer data (6,865 repeat buyers); resellers are a separate entity |
| Products and categories | **Supported** | Four categories, 37 subcategories |
| Sales channels | **Supported** | Two channels implied by the two facts; no channel dimension |
| Sales territories | **Supported** | 10 active regions, consistent across both facts |
| Sales rep performance | **Partially supported** | Reseller channel only |
| Promotions | **Partially supported** | Reseller discounts total 527,508; internet has none |
| Inventory | **Requires further investigation** | Daily stock exists; negative balances and carry-forward unresolved |
| Financial performance | **Requires further investigation** | Actuals to December 2013, budget only to November 2011. Revenue accounts do not match sales facts in a plain sum |
| Currency conversion | **Requires further investigation** | See §7 |
| Shipping and fulfillment | **Requires further investigation** | Order, due and ship dates exist; on-time performance not profiled |
| Customer satisfaction, call center | **Not supported** for current-state reporting | Isolated short windows |
| Returns, receivables, cash flow by transaction | **Not supported** | No such facts identified |

### Business questions the data can answer

- How are sales and gross margin trending, and how do they compare with the prior year?
- Which channel, territory, category and product drive sales and margin?
- Where is the business selling below standard cost?
- How are reseller reps performing against quota, through Q3 2013?
- Who are the online customers, and how many buy again?

## 9. Limitations and open questions

### Limitations

- Fictional sample data with re-based dates; it cannot be checked against real business records.
- Profiling was targeted. Descriptive columns were not scanned one by one.
- Finance account rollups (`Operator`, parent-child) were not applied, so the finance-to-sales difference is unexplained. The plain sum of revenue-type accounts is 25.69M, 37.74M and 44.65M for 2011–2013, against 25.27M, 34.04M and 49.93M in the sales facts.
- `AdventureWorks2025` (OLTP) was not accessed.

### Open questions

These are the questions as raised at discovery. Decisions made since, including the As Of Date, fiscal calendar, metric terms and scope, are recorded in [architecture.md](architecture.md), which also lists what remains open.

1. As Of Date: 2013-11-30, or a quarter or fiscal year end?
2. Calendar or fiscal (July–June) as the primary executive view?
3. Is "revenue" `SalesAmount`, excluding tax and freight?
4. Should reseller margin appear on the Executive Overview, and with what explanation?
5. Are quota comparisons required, given they stop at Q3 2013 and cover resellers only?
6. Are finance and inventory in scope for the first report?
7. May amounts be labeled USD?

## 10. Recommended next steps

Recorded at discovery. Where they differ from [architecture.md](architecture.md), for example on quota and employee scope, the architecture document governs.

1. **[R]** Answer open questions 1–3; they shape the model.
2. **[R]** Draft the Executive Overview specification in `docs/specs/` with audience, questions and candidate KPIs.
3. **[R]** Scope the first semantic model to both sales facts, quota, and the Date, Product, Territory, Customer, Reseller and Employee dimensions. Defer finance and inventory.
4. **[R]** Define metrics and the As Of Date rule in `docs/metrics.md`.
5. **[R]** Reuse the appendix queries as the independent SQL baseline for DAX reconciliation.

## Appendix: reproduction queries

Run against `AdventureWorksDW2025` with Windows Authentication. All are `SELECT` statements.

```sql
-- A1. Inventory and row counts
SELECT o.name, o.type_desc, SUM(p.rows) AS row_count
FROM sys.objects o
LEFT JOIN sys.partitions p ON p.object_id = o.object_id AND p.index_id IN (0,1)
WHERE o.type IN ('U','V') AND o.is_ms_shipped = 0
GROUP BY o.name, o.type_desc ORDER BY o.type_desc, o.name;

-- A2. Declared foreign keys and trust state
SELECT OBJECT_NAME(parent_object_id) AS child, OBJECT_NAME(referenced_object_id) AS parent,
       name, is_disabled, is_not_trusted
FROM sys.foreign_keys ORDER BY child, parent;

-- A3. Monthly coverage, sales and margin by channel
WITH s AS (
  SELECT 'Internet' AS channel, OrderDateKey, SalesOrderNumber, SalesAmount, TotalProductCost FROM dbo.FactInternetSales
  UNION ALL
  SELECT 'Reseller', OrderDateKey, SalesOrderNumber, SalesAmount, TotalProductCost FROM dbo.FactResellerSales)
SELECT OrderDateKey/100 AS month_key, channel,
       MIN(OrderDateKey) AS first_date, MAX(OrderDateKey) AS last_date,
       COUNT(DISTINCT OrderDateKey) AS order_dates, COUNT(DISTINCT SalesOrderNumber) AS orders,
       SUM(SalesAmount) AS sales, SUM(SalesAmount - TotalProductCost) AS gross_margin
FROM s GROUP BY OrderDateKey/100, channel ORDER BY month_key, channel;

-- A4. Sales line arithmetic and below-cost lines (repeat for FactInternetSales)
SELECT COUNT(*) AS line_count,
  SUM(CASE WHEN ABS(ExtendedAmount - OrderQuantity*UnitPrice) > 0.01 THEN 1 ELSE 0 END) AS bad_extended,
  SUM(CASE WHEN ABS(SalesAmount - (ExtendedAmount - DiscountAmount)) > 0.01 THEN 1 ELSE 0 END) AS bad_sales,
  SUM(CASE WHEN ABS(TotalProductCost - OrderQuantity*ProductStandardCost) > 0.01 THEN 1 ELSE 0 END) AS bad_cost,
  SUM(CASE WHEN SalesAmount < TotalProductCost THEN 1 ELSE 0 END) AS below_cost,
  SUM(CASE WHEN SalesAmount < TotalProductCost AND DiscountAmount = 0 THEN 1 ELSE 0 END) AS below_cost_no_discount
FROM dbo.FactResellerSales;

-- A5. Quota quarters and candidate key
SELECT DateKey, CalendarYear, CalendarQuarter, COUNT(*) AS row_count,
       COUNT(DISTINCT EmployeeKey) AS employees, SUM(SalesAmountQuota) AS quota
FROM dbo.FactSalesQuota GROUP BY DateKey, CalendarYear, CalendarQuarter ORDER BY DateKey;

-- A6. Product and employee history defects
SELECT COUNT(*) AS end_before_start FROM dbo.DimProduct WHERE EndDate < StartDate;
SELECT Status, CurrentFlag, COUNT(*) AS row_count FROM dbo.DimEmployee GROUP BY Status, CurrentFlag;

-- A7. Negative inventory
SELECT COUNT(*) AS row_count, COUNT(DISTINCT ProductKey) AS products,
       MIN(UnitsBalance) AS min_balance, MAX(DateKey) AS last_date
FROM dbo.FactProductInventory WHERE UnitsBalance < 0;

-- A8. Finance coverage by scenario
SELECT s.ScenarioName, f.DateKey/100 AS month_key, COUNT(DISTINCT f.DateKey) AS dates, COUNT(*) AS row_count
FROM dbo.FactFinance f JOIN dbo.DimScenario s ON s.ScenarioKey = f.ScenarioKey
GROUP BY s.ScenarioName, f.DateKey/100 ORDER BY s.ScenarioName, month_key;

-- A9. Internet unit price against list price, by currency
SELECT c.CurrencyAlternateKey, COUNT(*) AS line_count,
       SUM(CASE WHEN f.UnitPrice = p.ListPrice THEN 1 ELSE 0 END) AS at_list_price
FROM dbo.FactInternetSales f
JOIN dbo.DimCurrency c ON c.CurrencyKey = f.CurrencyKey
JOIN dbo.DimProduct p ON p.ProductKey = f.ProductKey
GROUP BY c.CurrencyAlternateKey;

-- A10. Territory consistency: fact against party geography and sales rep
SELECT
 (SELECT COUNT(*) FROM dbo.FactInternetSales f JOIN dbo.DimCustomer c ON c.CustomerKey = f.CustomerKey
   JOIN dbo.DimGeography g ON g.GeographyKey = c.GeographyKey WHERE g.SalesTerritoryKey <> f.SalesTerritoryKey) AS internet_vs_geography,
 (SELECT COUNT(*) FROM dbo.FactResellerSales f JOIN dbo.DimReseller r ON r.ResellerKey = f.ResellerKey
   JOIN dbo.DimGeography g ON g.GeographyKey = r.GeographyKey WHERE g.SalesTerritoryKey <> f.SalesTerritoryKey) AS reseller_vs_geography,
 (SELECT COUNT(*) FROM dbo.FactResellerSales f JOIN dbo.DimEmployee e ON e.EmployeeKey = f.EmployeeKey
   WHERE e.SalesTerritoryKey <> f.SalesTerritoryKey) AS reseller_vs_employee;

-- A11. Order-level consistency (repeat for FactResellerSales with ResellerKey, EmployeeKey)
SELECT COUNT(*) AS inconsistent_orders FROM (
  SELECT SalesOrderNumber FROM dbo.FactInternetSales GROUP BY SalesOrderNumber
  HAVING COUNT(DISTINCT OrderDateKey) > 1 OR COUNT(DISTINCT CustomerKey) > 1
      OR COUNT(DISTINCT SalesTerritoryKey) > 1 OR COUNT(DISTINCT CurrencyKey) > 1) x;

-- A12. Sales reason coverage
SELECT SUM(CASE WHEN n = 0 THEN 1 ELSE 0 END) AS lines_without_reason,
       SUM(CASE WHEN n > 1 THEN 1 ELSE 0 END) AS lines_with_several
FROM (SELECT COUNT(r.SalesReasonKey) AS n FROM dbo.FactInternetSales f
      LEFT JOIN dbo.FactInternetSalesReason r
        ON r.SalesOrderNumber = f.SalesOrderNumber AND r.SalesOrderLineNumber = f.SalesOrderLineNumber
      GROUP BY f.SalesOrderNumber, f.SalesOrderLineNumber) x;

-- A13. Internet order shape and repeat buyers
SELECT order_year, AVG(1.0 * line_count) AS lines_per_order FROM (
  SELECT SalesOrderNumber, MIN(OrderDateKey)/10000 AS order_year, COUNT(*) AS line_count
  FROM dbo.FactInternetSales GROUP BY SalesOrderNumber) o
GROUP BY order_year ORDER BY order_year;
SELECT COUNT(*) AS repeat_customers FROM (
  SELECT CustomerKey FROM dbo.FactInternetSales GROUP BY CustomerKey
  HAVING COUNT(DISTINCT SalesOrderNumber) > 1) x;

-- A14. Category mix by year and channel (includes January 2014)
WITH s AS (
  SELECT 'Internet' AS channel, OrderDateKey, ProductKey, SalesAmount, TotalProductCost FROM dbo.FactInternetSales
  UNION ALL
  SELECT 'Reseller', OrderDateKey, ProductKey, SalesAmount, TotalProductCost FROM dbo.FactResellerSales)
SELECT s.OrderDateKey/10000 AS order_year, s.channel, c.EnglishProductCategoryName,
       COUNT(*) AS line_count, SUM(s.SalesAmount) AS sales, SUM(s.SalesAmount - s.TotalProductCost) AS gross_margin
FROM s
JOIN dbo.DimProduct p ON p.ProductKey = s.ProductKey
JOIN dbo.DimProductSubcategory sc ON sc.ProductSubcategoryKey = p.ProductSubcategoryKey
JOIN dbo.DimProductCategory c ON c.ProductCategoryKey = sc.ProductCategoryKey
GROUP BY s.OrderDateKey/10000, s.channel, c.EnglishProductCategoryName
ORDER BY order_year, s.channel, c.EnglishProductCategoryName;

-- A15. Inventory roll-forward and movement after the last sale
WITH i AS (
  SELECT DateKey, UnitsIn, UnitsOut, UnitsBalance,
         LAG(UnitsBalance) OVER (PARTITION BY ProductKey ORDER BY DateKey) AS prior_balance
  FROM dbo.FactProductInventory)
SELECT SUM(CASE WHEN UnitsBalance <> prior_balance + UnitsIn - UnitsOut THEN 1 ELSE 0 END) AS roll_forward_breaks,
       SUM(CASE WHEN DateKey > 20140128 AND (UnitsIn <> 0 OR UnitsOut <> 0) THEN 1 ELSE 0 END) AS movements_after_last_sale
FROM i;

-- A16. Fiscal year naming, quarter and semester consistency
SELECT CalendarYear, CASE WHEN MonthNumberOfYear >= 7 THEN 'Jul-Dec' ELSE 'Jan-Jun' END AS half,
       MIN(FiscalYear) AS min_fy, MAX(FiscalYear) AS max_fy, COUNT(*) AS day_count,
       SUM(CASE WHEN FiscalYear <> CalendarYear + CASE WHEN MonthNumberOfYear >= 7 THEN 1 ELSE 0 END
                THEN 1 ELSE 0 END) AS differs_from_ending_year,
       SUM(CASE WHEN FiscalQuarter <> ((MonthNumberOfYear + 5) % 12) / 3 + 1 THEN 1 ELSE 0 END) AS bad_quarter,
       SUM(CASE WHEN FiscalSemester <> ((MonthNumberOfYear + 5) % 12) / 6 + 1 THEN 1 ELSE 0 END) AS bad_semester
FROM dbo.DimDate
GROUP BY CalendarYear, CASE WHEN MonthNumberOfYear >= 7 THEN 'Jul-Dec' ELSE 'Jan-Jun' END
ORDER BY CalendarYear, half;
```

Remaining figures (date ranges, finance revenue sums, product version breaches, discount totals) are direct `MIN`/`MAX`/`SUM`/`COUNT` aggregates over the columns named in the text.
