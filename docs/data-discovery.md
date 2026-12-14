# Source Data Discovery: AdventureWorksDW2025

Phase 1 discovery ahead of the **Executive Overview** report. All queries were read-only against `AdventureWorksDW2025` (build `17.0.1000.3`).

**Evidence labels:** **[V]** verified by query · **[I]** inference from verified facts · **[A]** assumption, not tested · **[R]** recommendation. Unlabeled table content is verified, except *Purpose*, *Domain* and classification, which are interpretations of names and data.

## 1. Executive summary

- **[V]** The warehouse has 31 user tables and 5 views. The core of an executive view is two sales facts (internet and reseller) with shared date, product, promotion, currency and territory dimensions.
- **[V]** Sales dates differ by channel: internet runs to **2014-01-28**, reseller to **2013-11-29**. January 2014 internet sales contain only accessories and clothing, with no bikes.
- **[V]** Gross margin differs sharply by channel (sales less standard product cost): internet about **41%**, reseller about **0.6%** over all years and **negative in 2013**.
- **[V]** Core sales data is internally consistent: no null measures, no orphaned declared keys, and line arithmetic reconciles.
- **[V]** Quotas cover reseller sales reps only and end at Q3 2013. Finance budget data ends in November 2011.
  - *Later clarification:* the quota coverage finding is superseded by §13. Mapping each source date to its nearest quarter start gives Q1 2011 to Q4 2013, for 14 representatives and 3 managers.
- **[V]** `DimDate.FiscalYear` is inconsistent: its naming convention changes on 2011-01-01 (§4). Do not use it as supplied.
- **[R]** Candidate As Of Date: **2013-11-30**, the latest month-end where both channels are complete. Since adopted; see [metrics.md](metrics.md) §4.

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
- **[R]** Geography and territory create two paths to the same dimension. Resolve this in model design. **Decided:** geography is flattened into `Dim_Customer`, leaving one path ([architecture.md](architecture.md) §7).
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

*Later clarification:* the quota dates above are raw source dates. §13 maps them to quarters and supersedes the quota coverage statements in this section and §1, including "no Q4 2013 quota" below.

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

### Candidate As Of Dates evaluated at discovery

| Candidate | Advantages | Limitations |
|---|---|---|
| **2013-11-30** (suggested) | Both channels complete for the month; current and prior year-to-date comparable | Omits December 2013 internet sales; no Q4 2013 quota |
| 2013-09-30 | Complete quarter with quota; end of FY2014 Q1 | Drops October and November |
| 2013-06-30 | Complete fiscal year FY2013, with quotas | Five months older than the latest common data |
| 2013-12-31 | Full calendar year; matches finance actuals | No reseller December, so totals and trends appear to collapse |
| 2014-01-28 | Latest transaction date | Internet only, no bikes; badly misleading for "today" |

**[R]** Use 2013-11-30, derived from data (last month-end covered by both sales facts) in one central place instead of typed into measures. A simple `MIN` of the two latest order dates gives 2013-11-29, so the rule needs month-end logic. **Superseded:** the cutoff is a maintained, approved value, not calculated from transaction dates.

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
| Internet lines per order average 1.00 (2011), 1.04 (2012), 2.48 (2013) | Order composition changed, so order counts and average order value are not comparable across years. Internet order growth **requires further investigation** and must not be read as equivalent underlying business growth. Investigated in §11.2 |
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
| Shipping and fulfillment | **Not supported** (profiled 2026-12-13, §14) | Due and ship dates are fixed offsets of the order date and freight is a fixed 2.5% of sales, with no late shipments or partial shipments |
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

These are the questions as raised at discovery. Decisions made since are recorded elsewhere: the As Of Date, fiscal calendar and metrics in [metrics.md](metrics.md); scope and open design questions in [architecture.md](architecture.md).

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

## 11. Targeted investigation for the Executive Overview

Follow-up on questions raised by the [report requirements](specs/executive-overview.md). Queries are B1–F5 in the appendix and G1 in §11.7. The stakeholder has since decided Daily and WTD treatment, warnings, date limits, the cutoff approach and currency labeling; **[metrics.md](metrics.md) holds the approved rules**, and the **[R]** items below are the recommendations as first made.

### 11.1 Transaction date granularity

| Measure **[V]** | Internet | Reseller |
|---|---|---|
| Order dates per month, 2011–2013 | 27–31 | 1–2 |
| Sales on the 1st of a month | 3.3% | 7.6% (4 dates) |
| Sales in the last four days of a month | 12.5% | 92.4% (36 dates) |
| Sales on other days | 84.1% | None |
| Weekday share of sales | Even, 14.0–14.8% | Uneven, 9.2–18.2% |
| Average orders per order date | 24 | 94 |

Effect on each of the 700 effective dates from 2012-01-01 to 2013-11-30:

| Period | Reseller CY empty | Reseller data on only one side of CY/PY | Internet CY empty |
|---|---:|---:|---:|
| Daily | 673 (96%) | 50 | 0 |
| WTD | 606 (87%) | 44 | 0 |
| MTD | 645 (92%) | 124 | 0 |

- **[I]** Reseller dates record periodic (month-end) posting, not daily selling activity.
- **[I]** The problem is not limited to Daily and WTD. At mid-month dates, MTD has no reseller sales, and QTD and YTD lag by up to one month.
- **[R]** Daily and WTD: show values only when the channel selection is **Internet only**; when Reseller is included, show blank with an explanation. A caveat alone would leave a total that is mostly posting timing. **Superseded:** all three sales and executive reports offer Daily and WTD and show recorded actuals; safeguards act on variances ([metrics.md](metrics.md) §5 and §8).
- The source does not establish why reseller orders are recorded this way. The inferences above, including the QTD and YTD "lag", do not show that sales accumulate during the month before being recorded.
- **[R]** MTD, QTD and YTD: show a visible caveat when the effective date is not a month-end. **Superseded** for Executive Overview and Reseller Sales Performance, which allow month-end dates only.
- Transaction dates are not modified or redistributed.

### 11.2 Internet order growth, July–November

| Internet, July–November **[V]** | 2012 | 2013 |
|---|---:|---:|
| Orders | 1,446 | 9,943 |
| Order lines | 1,446 | 24,676 |
| Units Sold | 1,446 | 24,676 |
| Net Sales | 2,527,768 | 7,824,451 |
| Gross Profit | 1,063,265 | 3,237,248 |
| Active Consumers | 1,446 | 8,961 |
| Consumers with a first purchase in the period | 1,446 | 5,422 |
| Average Order Value | 1,748 | 787 |
| Average Selling Price | 1,748 | 317 |
| Lines per Order / Units per Order | 1.00 | 2.48 |
| Orders per Consumer | 1.00 | 1.11 |

| Category: orders containing it / Net Sales **[V]** | 2012 | 2013 |
|---|---:|---:|
| Bikes | 1,446 / 2,527,768 | 4,655 / 7,363,966 |
| Accessories | None | 8,108 / 309,698 |
| Clothing | None | 3,354 / 150,787 |

Contribution to the 8,497 additional orders **[V]**:

- **5,288 (62%)** are orders with no bike, a type that does not exist in the 2012 period.
- **3,209 (38%)** are more orders containing a bike (1,446 to 4,655).

Also **[V]:** internet accessory and clothing sales first appear on **2012-12-28**. Of the 5.30M Net Sales increase, bikes account for 4.84M (91%), so order growth and sales growth have different drivers.

**Possible explanations, not established:** accessories and clothing were first offered online, or the source began recording them then. Nothing in the warehouse shows which.

**[R]** Present order, AOV and ASP comparisons that cross 2012-12-28 with a note. Consider showing bike-containing orders as context.

### 11.3 Currency

- **[V]** Internet: each product has a single unit price, even when sold in six currencies.
- **[V]** Reseller: all 3,200 undiscounted product-month combinations sold in two or more currencies have an identical unit price.
- **[V]** The corresponding average exchange rates differ widely (for example GBP 1.37–1.65 and FRF 0.14–0.16), and the USD rate is always 1.0000.
- **[V]** Standard cost matches the product dimension on every line, whatever the currency key.
- **[V]** No column or extended property states the currency of stored amounts.
- **[V]** Currency codes mostly follow territory country, but not always: France and Germany internet sales are mostly coded USD.
- **[I]** `SalesAmount` and `TotalProductCost` are in one common currency. `CurrencyKey` does not give their denomination.
- **[I]** That currency is probably USD, the base of the rate table. The source does not establish it.
- **[R]** USD labeling is not verified. Either show amounts without a currency symbol, or label them "USD (assumed)" with that disclosure. Apply no conversion. **Decided:** no symbol or code.

### 11.4 Identifiers and grain

| Check **[V]** | Result |
|---|---|
| Order-line key `SalesOrderNumber, SalesOrderLineNumber` | Unique in both facts (primary keys) |
| Orders | Internet 27,659; reseller 3,796; none shared |
| Order number ranges | Interleaved (both `SO…`); nothing enforces separation |
| Line numbers | 11 reseller orders have gaps; do not assume they are contiguous |
| Consumer keys | 18,484 rows, one per surrogate and business key |
| Reseller keys | 701 rows, one per surrogate and business key |
| Dimension versions | None for consumers or resellers; products have versions (§4) |
| Names | 14 repeated consumer names and 2 repeated reseller names; not identifiers |
| Shared columns | Same data types; reseller measures are nullable but contain no nulls |
| Shared products | 142 product keys sold in both channels |

**Relevant to a combined `Fact_Sales`** (as recorded at discovery):
- Common measures and the date, product, promotion, currency and territory keys are compatible.
- A channel attribute is needed, and **channel + order number + line number** is the safe key.
- Consumer and reseller keys need separate columns or an entity-type qualifier; employee applies to reseller only.

**Decided:** a combined `Fact_Sales` with a unified, type-qualified `Dim_Customer`; see [architecture.md](architecture.md) §6–§7. Order-number format validation is pending.

### 11.5 Reporting date coverage and completeness

**Coverage [V]**
- Internet is daily from 2010-12-29. Three dates have no sales: 2011-02-13, 2011-03-11 and 2011-04-23.
- First full calendar month: January 2011. FY2011 is partial (from December 2010); FY2014 is partial (to the cutoff).
- 24 complete months, needed for R12M with its prior year, first exist at **2012-12-31**.
- The four displaced reseller batches (dated 2011-03-01, 05-01, 07-01 and 08-01) distort some later comparisons: PY R12M holds an extra month at the February, April, June and July 2013 month-ends, and PY fiscal YTD holds an extra month for every date in FY2013.

| Earliest selectable date | Gains | Costs |
|---|---|---|
| **2012-12-31** (recommended) | Every period has a PY inside data coverage | Some comparisons are distorted and need flags; early PY months have no reseller data |
| 2013-07-01 | PY fiscal YTD is free of displacement | Five months of history; July 2013 R12M still affected |
| 2013-08-01 | All PY windows are free of displacement | Only four months of history |

**Completeness**
- **[V]** No load, audit or extract-date column exists.
- **The source cannot distinguish verified zero activity, missing transactions and incomplete periods.**
- **[R]** Treat the cutoff as an approved, maintained value, and check that it does not exceed the month-end of the earlier channel's latest order date. The check can catch a cutoff that is too late; it cannot prove completeness. **Decided:** a maintained, approved cutoff, not inferred from transaction dates; the check is not part of the decision.
- **[R]** Treat absent data as "no recorded transactions" and show blank, not zero. **Decided.**

### 11.6 Displaced reseller postings

**Source dates [V]** (query F1). 36 of the 40 reseller posting dates fall on the 28th–31st. Four fall on the 1st, all in 2011:

| Posting date | Net Sales | Evident month **[I]** | Empty month |
|---|---:|---|---|
| 2011-03-01 | 1,165,897 | February 2011 | February |
| 2011-05-01 | 2,324,136 | April 2011 | April |
| 2011-07-01 | 713,117 | June 2011 | June |
| 2011-08-01 | 1,900,789 | July 2011 (August also has 2011-08-29) | — |

**Affected prior-year windows** at selectable dates 2012-12-31 to 2013-11-30 **[V]** (F2, F3):

| Period | Affected effective dates | Extra amount in PY | Overstatement of PY reseller sales |
|---|---|---:|---:|
| Fiscal YTD | All 182 dates, 2012-12-31 to 2013-06-30 | 713,117 | 2.9% to 7.2% |
| R12M | 2013-02-28, 04-30, 06-30, 07-31 | 0.71M to 2.32M | 2.9% to 9.8% |
| MTD, QTD, calendar YTD | None | — | — |
| Default date 2013-11-30 | None, in any period | — | — |

PY **trend** months February–August 2011 are also affected: February, April and June are empty, March, May and August hold two postings, and July holds June's.

**Equal date boundaries can still be non-comparable [V]** (F4, F5). This is separate from the displacement and comes from posting days varying between the 28th and 31st:

- August–November 2013 each post one or two tiny orders on the 28th and the main batch on the 29th. At 2013-11-28, reseller MTD is 756 against 1,987,873 for the same dates in 2012. The same occurs at 08-28, 09-28 and 10-28.
- On 2 further selectable dates, CY includes a month's posting and same-date PY does not yet.
- A same-date PY for 2013-02-28 ends at 2012-02-28 and omits 2,885,359 posted on 2012-02-29.

**Assessment**
- The displacement is **isolated** (four dates in 2011), though it reaches 2013 comparisons. Variation in month-end posting day is **systematic**.
- **[I]** Date re-basing caused the displacement. The source holds no original date, so the intended month **cannot be proven**. This is a known limitation.
- **[R]** Keep every transaction on its recorded date. Identify affected comparisons, show CY and PY as recorded, and blank their variances. Handle mid-month cases with the partial-month warning, and compare month-end dates with PY month-ends. **Decided:** approved; see [metrics.md](metrics.md) §5 and §8. Month-end-only selection has since removed mid-month cases from Executive Overview and Reseller Sales Performance.

### 11.7 Late November 2013 by day

**[V]** Order lines / distinct orders / units / Net Sales; "—" means no recorded transactions.

| Date | Internet | Reseller |
|---|---|---|
| 2013-11-25 | 170 / 71 / 170 / 59,939.05 | — |
| 2013-11-26 | 158 / 65 / 158 / 64,306.09 | — |
| 2013-11-27 | 163 / 67 / 163 / 45,770.83 | — |
| 2013-11-28 | 196 / 81 / 196 / 74,052.03 | 2 / 1 / 4 / 755.78 |
| 2013-11-29 | 124 / 48 / 124 / 44,650.70 | 3,002 / 179 / 10,260 / 3,415,479.07 |
| 2013-11-30 | 140 / 60 / 140 / 35,496.03 | — |

- **[V]** Internet recorded transactions on all six days; its last November date is 2013-11-30.
- **[V]** Reseller's last November date is 2013-11-29, which holds almost all of the reseller value shown.
- **[I]** This supports month-end date selection where reseller sales are included, and daily date selection for internet sales.
- **It does not establish source completeness.** A day without reseller rows may have had no sales or missing data.

```sql
-- G1. Late November 2013 by date and channel, then last November date per channel
WITH s AS (
  SELECT 'Internet' ch, OrderDateKey k, SalesOrderNumber o, OrderQuantity q, SalesAmount a
  FROM dbo.FactInternetSales WHERE OrderDateKey BETWEEN 20131101 AND 20131130
  UNION ALL
  SELECT 'Reseller', OrderDateKey, SalesOrderNumber, OrderQuantity, SalesAmount
  FROM dbo.FactResellerSales WHERE OrderDateKey BETWEEN 20131101 AND 20131130)
SELECT CONVERT(char(10), d.FullDateAlternateKey, 120), c.ch, COUNT(s.o), COUNT(DISTINCT s.o),
       SUM(CAST(s.q AS int)), SUM(s.a)
FROM dbo.DimDate d
CROSS JOIN (VALUES ('Internet'),('Reseller')) c(ch)
LEFT JOIN s ON s.k = d.DateKey AND s.ch = c.ch
WHERE d.DateKey BETWEEN 20131125 AND 20131130
GROUP BY d.FullDateAlternateKey, c.ch
ORDER BY 1, 2;

SELECT 'Last in Nov 2013', c.ch,
  (SELECT MAX(k) FROM (SELECT 'Internet' ch, OrderDateKey k FROM dbo.FactInternetSales
                       UNION ALL SELECT 'Reseller', OrderDateKey FROM dbo.FactResellerSales) x
   WHERE x.ch = c.ch AND x.k BETWEEN 20131101 AND 20131130)
FROM (VALUES ('Internet'),('Reseller')) c(ch);
```

## 12. Customer Analytics profiling (Step 28, 2026-12-11)

Read-only profiling of `FactInternetSales` and `DimCustomer` for the Customer Analytics design ([specs/customer-analytics.md](specs/customer-analytics.md)). Figures run to the 2013-11-30 cutoff unless stated. Business rules: [metrics.md](metrics.md) §9. Reproduced by [100_customer_foundation_validation.sql](../sql/validation/100_customer_foundation_validation.sql) where marked CA-*.

- **[V] Scale:** 18,484 consumers, all with sales. 16,836 consumers and 24,596 orders fall on or before the cutoff. 2,905 consumers and 3,063 orders fall after it (December 2013 to January 2014) (CA-SNP-06, CA-ORD-08).
- **[V] Grain:** every order has exactly one customer and one date (CA-ORD-01). Each consumer has one territory (CA-SNP-09). 53 entity-date groups across both channels hold more than one order and are sequenced by order number (CA-SEQ-05).
- **[V] First purchase:** `DimCustomer.DateFirstPurchase` equals the first recorded order for every consumer (CA-SEQ-04). It comes from the same data and doesn't independently confirm acquisition.
- **Orders per consumer to the cutoff:** 1 order: 10,890 (64.7%); 2: 4,826; 3: 946; 4–7: 139; 11–25: 35. All 35 customers with 11 or more orders were first observed in 2013 and average about 47 per order, which matches the order composition change (§11.2).
- **Returning behavior begins in late 2012:** returning customers per month are 0 until November 2012, 43 in December 2012, and 903 in November 2013. Customers first observed in 2011–2012 reorder almost only in 2013 (44 repeat orders in 2012, 5,305 in 2013). The minimum time to a second order is 383 days for the 2011 cohort. Cohort retention rates therefore follow the calendar, not customer behavior.
- **Acquisition step:** first observed customers run at about 144–325 a month from January 2011 to January 2013, then about 1,050–1,160 a month from February 2013. The source doesn't explain the step.
- **[V] Warning boundaries (Step 28.2, 2026-12-11):** these exact dates set the customer warning rules ([metrics.md](metrics.md) §9).
  - The **first repeat Internet order is dated 2012-12-28**, with 44 repeat orders from 2012-12-28 to 12-31 and none earlier. The date is the same as the order composition change (§11.2).
  - The acquisition step is a **daily step on 2013-01-28**, not a February change. Daily first observed customers run at 3–10 until 2013-01-27, then 41 on 2013-01-28 and about 38 a day afterwards. Monthly averages per day are 10.0 in December 2012, 10.5 in January 2013, 38.8 in February 2013 and 37.5 in March 2013.
  - The independent oracle ([101_customer_model_oracle.sql](../sql/validation/101_customer_model_oracle.sql)) reproduces both boundaries in the warning expectations.
- **[V] Same-day first orders:** 8 consumers placed two or more orders on their first observed date. Each counts once as New ([validation.md](validation.md) §9.21).
- **Purchase intervals:** gaps between consecutive orders have a median of 272 days, P75 522 and P90 691. Median time to a second order by first observed year: 650 days (2011), 357 (2012), 80 (2013).
- **Recency at the cutoff:** 0–90 days 5,703; 91–180 days 4,796; 181–365 days 5,444; over 365 days 893.
- **Value concentration at the cutoff:** decile 1 holds 38.9% of observed Net Sales (CA-DEC-05), and the top 30% hold 81.3%. Median observed Net Sales per customer is 554. No customer has negative Gross Profit.
- **Cohort maturity:** at the cutoff, observation ranges from 0 to 1,065 days. Early cohorts are small (14 customers in December 2010, 438 in Q1 2011).

## 13. Reseller and sales force profiling (Steps 29.1–29.2, 2026-12-12)

- **[V]** `FactSalesQuota` (163 rows) is employee × quarter for 17 employees (14 representatives, 3 managers). Source dates fall **0 to 4 days before** a calendar quarter start; the source quarter label follows the raw date (two "2011 Q3" rows, no Q2). Nearest-quarter mapping gives one row per employee and quarter, Q1 2011 to Q4 2013.
- **[V]** Correlation of quota with the same employee's quarterly sales is 0.95 after mapping, against 0.82 using the source quarter.
- **[V] Quota currency and basis are not stated:** no currency column, no extended properties, all 146 complete-quarter quotas are round thousands. Attainment of complete quarters would be 0.847 on `SalesAmount`, 0.852 on `ExtendedAmount` and 0.936 with tax and freight, so the data cannot settle the basis. **[I]** Quota is assumed comparable to Net Sales; this is unverified.
- **[V]** Sales without a matching quota total 1,444,683: Q4 2010 489,329 (9 employees, before quotas begin), Q4 2011 729,201 (2), Q4 2012 226,153 (2). Quota-eligible plus unquoted sales equal reseller Net Sales 80,450,596.98.
- **[V]** Q4 2013 has quota but reseller data only to November; December is missing. Resellers post in a quarterly rhythm, so partial quarters cannot be pro-rated defensibly.
- **[V]** Each order has one employee and one territory. 210 of 635 resellers were served by more than one representative; 3 reseller-dates have two orders credited to different representatives. No formal account assignment exists.
- **[V]** `DimEmployee.SalesTerritoryKey` contradicts recorded sales territories; it is not used.
- **[V]** Resellers order about quarterly (median gap 92 days for every business type), contradicting the declared `OrderFrequency`. 60 reseller orders (56 accounts) follow a gap of more than 6 months.
- **[V]** The 2011-07-01 reseller posting (713K, suspected June 2011) falls in Q3 2011 quota; recorded dates are preserved.

## 14. Order and fulfillment feasibility (Step 30.1, 2026-12-13)

Targeted, read-only profiling of the due date, ship date, freight and shipping attributes of `FactInternetSales` and `FactResellerSales`, to decide whether an Order & Fulfillment Analytics page is justified. The reporting views expose none of these columns, so the facts were profiled directly. Reproduction scripts: [fulfillment_dw_profiling.sql](../sql/discovery/fulfillment_dw_profiling.sql) (P1–P9) and [fulfillment_followup_and_phase2_signal.sql](../sql/discovery/fulfillment_followup_and_phase2_signal.sql). **Decision (approved 2026-12-13):** the page is deferred ([architecture.md](architecture.md) §12).

### 14.1 Observed date and amount patterns [V]

| Check | Internet | Reseller |
|---|---|---|
| Lines / orders | 60,398 / 27,659 | 60,855 / 3,796 |
| NULL due or ship dates; date keys disagreeing with datetimes; time components | 0 | 0 |
| Order → ship (days) | 7 on every line | 7 on 60,846 lines; 8 on 9 lines (5 orders) |
| Order → due (days) | 12 on every line | 12; 13 on the same 5 orders |
| Ship → due (days) | 5 on every line | 5 on every line |
| Ship date after due date | 0 | 0 |
| Ship date before order date | 0 | 0 |
| Orders with more than one order, ship or due date, territory, tracking number or PO across lines | 0 | 0 |
| Interval by order year (2010–2014) and territory | One value per year; same in every territory | One value per year, except 2013 (the 5 orders) |
| Freight ÷ Sales Amount, per line | 2.5% on every line (0.0249–0.0250: rounding only); none zero | Same |
| Tax ÷ Sales Amount, per line | 8% on every line | 8% on every line |
| Carrier tracking number, customer PO number | NULL on every line | One per order, never shared between orders; no carrier, method or status attribute |
| Ship date range | 2011-01-05 to 2014-02-04 | 2011-01-05 to 2013-12-06 |
| Freight per order / average order value | 26.54 / 1,061.45 | 529.84 / 21,193.52 (both exactly 2.5%) |

- **[V]** The five 8-day reseller orders are SO65089, SO67203, SO67204, SO69309 and SO71691: the small orders dated the 28th of August–November 2013 that precede each month's main posting on the 29th (§11.6). Ship and due dates moved together, so ship → due is still 5 days.
- **[V]** Ship weekday follows order weekday exactly: even across the week for Internet, the posting-date pattern for Reseller (§11.1).
- **[V] Cutoff leakage:** of orders dated on or before the 2013-11-30 cutoff, 454 of 24,596 Internet orders and 180 of 3,796 Reseller orders (3,416,235 Net Sales: every reseller order of 2013-11-28 and 11-29) ship after the cutoff.

### 14.2 Observed patterns versus verified generation rules

| Statement | Status |
|---|---|
| Ship date = order date + 7, due date = order date + 12, freight = 2.5% and tax = 8% of Sales Amount, in every row except the 5 orders | **[V] Observed** in every row of the current data |
| These values were **generated** from the order date and sales amount, not recorded by an operational process | **[I] Inferred** from zero variance across 121,253 lines, all years, territories and channels. No documentation, column property or lineage in the warehouse states a generation rule, so the rule is **not independently verified** |
| The 8-day interval on 5 orders is a side effect of date re-basing, not a genuine delay | **[I] Inferred** from their coincidence with the known 28th-of-month posting anomaly (§11.6); cannot be proven |
| Ship date is the delivery date | **Not established and not assumed.** No delivery, receipt or carrier event exists |

### 14.3 Metric suitability

| Candidate | Assessment | Reason |
|---|---|---|
| Order-to-ship lead time, fulfillment cycle time | **Unsuitable** | Constant 7 days (8 on 5 orders). A KPI, distribution or trend would display a constant. No delivery date exists, so true cycle time cannot be measured |
| On-time shipment %, late shipment frequency and severity | **Unsuitable** | No line ships after its due date; ship is always 5 days before due. The result is 100% by construction and carries no operational information |
| Shipment volume, shipment seasonality, weekday pattern | **Unsuitable** | Identical to order volume shifted by one week; order trends are already on the Executive Overview and Channel & Territory pages |
| Channel and territory fulfillment differences | **Unsuitable** | The same interval applies in every channel and territory |
| Freight per order, freight % of sales (freight economics) | **Unsuitable** | Freight is 2.5% of Sales Amount on every line, so freight % is a constant and freight per order is 2.5% × Average Order Value (already on Channel & Territory). It is an allocation, not an observed shipping cost |
| Backlog, unfulfilled or partially shipped orders, fill rate, OTIF, delivery performance | **Not supported** | One ship date per order; no shipped quantity, order status, ship method, carrier or delivery date. Orders shipping after the cutoff are a fixed 7-day offset applied to month-end reseller postings, not a backlog: a ship-date view at 2013-11-30 would show almost all November reseller sales as unshipped, which would mislead |

### 14.4 Phase 2 signal: `AdventureWorks2025` (not Phase 2 discovery)

A single aggregate query per table, to judge whether the transactional database could support operational analytics later. No grain, key, coverage or quality validation was performed.

- **[V] Sales orders:** every `Sales.SalesOrderHeader` row has Status 5 (Shipped); one ship method per channel; the same 7/12-day intervals (8/13 on 9 orders). The OLTP source does not add sales fulfillment variation.
- **[V] Purchasing:** `Purchasing.PurchaseOrderHeader` (4,012 orders, 5 ship methods) has a fixed 9-day order-to-ship interval, except 12 orders at 25 days.
- **[V] Production:** `Production.WorkOrder` (72,591 work orders) shows genuine variation: cycle times of 10–32 days (13 distinct values), and 22,790 (31%) end after their due date, by −1 to 21 days.
- **[V] Date range:** OLTP order and work-order dates run from 2022 to 2025; warehouse transactions run from 2010 to 2014. The two cannot be combined without an explicit alignment decision.
- **[R]** Manufacturing & Production Analytics (for example work-order punctuality and cycle time) is a potential **Phase 2** candidate. It requires independent source discovery of `AdventureWorks2025` first ([architecture.md](architecture.md) §2).

## Appendix: reproduction queries

Run against `AdventureWorksDW2025` with Windows Authentication. All are `SELECT` statements. With the ODBC Driver 18 `sqlcmd`, add `-C` to accept the local server certificate.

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

### Targeted investigation queries (section 11)

```sql
-- B1 day-of-month bucket|ch|dates|lines|pct lines|pct sales
WITH s AS (SELECT 'I' ch,OrderDate d,SalesAmount a FROM dbo.FactInternetSales UNION ALL SELECT 'R',OrderDate,SalesAmount FROM dbo.FactResellerSales),
b AS (SELECT ch,d,a, CASE WHEN DAY(d)=1 THEN '1 first' WHEN DATEDIFF(day,d,EOMONTH(d))<=3 THEN '3 last4' ELSE '2 middle' END bk FROM s)
SELECT bk,ch,COUNT(DISTINCT d),COUNT(*),CAST(100.0*COUNT(*)/SUM(COUNT(*)) OVER(PARTITION BY ch) AS decimal(5,1)),CAST(100*SUM(a)/SUM(SUM(a)) OVER(PARTITION BY ch) AS decimal(5,1)) FROM b GROUP BY bk,ch ORDER BY ch,bk;

-- B2 weekday|ch|dates|pct orders|pct sales
WITH s AS (SELECT 'I' ch,OrderDate d,SalesOrderNumber o,SalesAmount a FROM dbo.FactInternetSales UNION ALL SELECT 'R',OrderDate,SalesOrderNumber,SalesAmount FROM dbo.FactResellerSales)
SELECT DATENAME(weekday,d),ch,COUNT(DISTINCT d),CAST(100.0*COUNT(DISTINCT o)/SUM(COUNT(DISTINCT o)) OVER(PARTITION BY ch) AS decimal(5,1)),CAST(100*SUM(a)/SUM(SUM(a)) OVER(PARTITION BY ch) AS decimal(5,1)) FROM s GROUP BY DATENAME(weekday,d),DATEPART(weekday,d),ch ORDER BY ch,DATEPART(weekday,d);

-- B3 ch|year|months with data|min dates per month|avg|max
WITH m AS (SELECT 'I' ch,OrderDateKey/100 m,COUNT(DISTINCT OrderDateKey) n FROM dbo.FactInternetSales GROUP BY OrderDateKey/100 UNION ALL SELECT 'R',OrderDateKey/100,COUNT(DISTINCT OrderDateKey) FROM dbo.FactResellerSales GROUP BY OrderDateKey/100)
SELECT ch,m/100,COUNT(*),MIN(n),CAST(AVG(1.0*n) AS decimal(4,1)),MAX(n) FROM m GROUP BY ch,m/100 ORDER BY 1,2;

-- B4 ship lag days ch|min|max ; orders per order date ch|avg|max
SELECT 'I',MIN(DATEDIFF(day,OrderDate,ShipDate)),MAX(DATEDIFF(day,OrderDate,ShipDate)),COUNT(DISTINCT SalesOrderNumber)/COUNT(DISTINCT OrderDateKey) FROM dbo.FactInternetSales UNION ALL SELECT 'R',MIN(DATEDIFF(day,OrderDate,ShipDate)),MAX(DATEDIFF(day,OrderDate,ShipDate)),COUNT(DISTINCT SalesOrderNumber)/COUNT(DISTINCT OrderDateKey) FROM dbo.FactResellerSales;

-- B5 effective dates 2012-01-01..2013-11-30: ch|dates|daily CY empty|daily one side only|WTD CY empty|WTD one side only|MTD CY empty|MTD one side only
WITH days AS (SELECT FullDateAlternateKey d, DATEADD(day,-((DayNumberOfWeek+5)%7),FullDateAlternateKey) mon FROM dbo.DimDate WHERE FullDateAlternateKey BETWEEN '20120101' AND '20131130'),
s AS (SELECT DISTINCT 'I' ch,CAST(OrderDate AS date) d FROM dbo.FactInternetSales UNION ALL SELECT DISTINCT 'R',CAST(OrderDate AS date) FROM dbo.FactResellerSales),
f AS (SELECT c.ch, x.d,
 CASE WHEN EXISTS(SELECT 1 FROM s WHERE s.ch=c.ch AND s.d=x.d) THEN 1 ELSE 0 END dc,
 CASE WHEN EXISTS(SELECT 1 FROM s WHERE s.ch=c.ch AND s.d=DATEADD(day,-364,x.d)) THEN 1 ELSE 0 END dp,
 CASE WHEN EXISTS(SELECT 1 FROM s WHERE s.ch=c.ch AND s.d BETWEEN x.mon AND x.d) THEN 1 ELSE 0 END wc,
 CASE WHEN EXISTS(SELECT 1 FROM s WHERE s.ch=c.ch AND s.d BETWEEN DATEADD(day,-364,x.mon) AND DATEADD(day,-364,x.d)) THEN 1 ELSE 0 END wp,
 CASE WHEN EXISTS(SELECT 1 FROM s WHERE s.ch=c.ch AND s.d BETWEEN DATEFROMPARTS(YEAR(x.d),MONTH(x.d),1) AND x.d) THEN 1 ELSE 0 END mc,
 CASE WHEN EXISTS(SELECT 1 FROM s WHERE s.ch=c.ch AND s.d BETWEEN DATEFROMPARTS(YEAR(x.d)-1,MONTH(x.d),1) AND DATEADD(year,-1,x.d)) THEN 1 ELSE 0 END mp
 FROM days x CROSS JOIN (VALUES('I'),('R')) c(ch))
SELECT ch,COUNT(*),SUM(1-dc),SUM(CASE WHEN dc<>dp THEN 1 ELSE 0 END),SUM(1-wc),SUM(CASE WHEN wc<>wp THEN 1 ELSE 0 END),SUM(1-mc),SUM(CASE WHEN mc<>mp THEN 1 ELSE 0 END) FROM f GROUP BY ch;

-- B6 internet Jul-Nov year|orders|lines|units|net sales|gross profit|consumers|new consumers|AOV|ASP|lines/order|units/order|orders/consumer
SELECT f.OrderDateKey/10000, COUNT(DISTINCT SalesOrderNumber), COUNT(*), SUM(OrderQuantity), CAST(SUM(SalesAmount) AS bigint), CAST(SUM(SalesAmount-TotalProductCost) AS bigint), COUNT(DISTINCT f.CustomerKey),
 COUNT(DISTINCT CASE WHEN c.DateFirstPurchase>=DATEFROMPARTS(f.OrderDateKey/10000,7,1) THEN f.CustomerKey END),
 CAST(SUM(SalesAmount)/COUNT(DISTINCT SalesOrderNumber) AS decimal(10,2)), CAST(SUM(SalesAmount)/SUM(OrderQuantity) AS decimal(10,2)), CAST(1.0*COUNT(*)/COUNT(DISTINCT SalesOrderNumber) AS decimal(5,2)), CAST(1.0*SUM(OrderQuantity)/COUNT(DISTINCT SalesOrderNumber) AS decimal(5,2)), CAST(1.0*COUNT(DISTINCT SalesOrderNumber)/COUNT(DISTINCT f.CustomerKey) AS decimal(5,3))
FROM dbo.FactInternetSales f JOIN dbo.DimCustomer c ON c.CustomerKey=f.CustomerKey WHERE (f.OrderDateKey/100)%100 BETWEEN 7 AND 11 AND f.OrderDateKey/10000 IN(2012,2013) GROUP BY f.OrderDateKey/10000 ORDER BY 1;

-- B7 category year|category|orders containing|lines|units|net sales|gross profit
SELECT f.OrderDateKey/10000,pc.EnglishProductCategoryName,COUNT(DISTINCT SalesOrderNumber),COUNT(*),SUM(OrderQuantity),CAST(SUM(SalesAmount) AS bigint),CAST(SUM(SalesAmount-TotalProductCost) AS bigint)
FROM dbo.FactInternetSales f JOIN dbo.DimProduct p ON p.ProductKey=f.ProductKey JOIN dbo.DimProductSubcategory sc ON sc.ProductSubcategoryKey=p.ProductSubcategoryKey JOIN dbo.DimProductCategory pc ON pc.ProductCategoryKey=sc.ProductCategoryKey
WHERE (f.OrderDateKey/100)%100 BETWEEN 7 AND 11 AND f.OrderDateKey/10000 IN(2012,2013) GROUP BY f.OrderDateKey/10000,pc.EnglishProductCategoryName ORDER BY 1,2;

-- B8 year|basket|orders|lines|net sales
WITH o AS (SELECT f.OrderDateKey/10000 y, SalesOrderNumber so, MAX(CASE WHEN pc.EnglishProductCategoryName='Bikes' THEN 1 ELSE 0 END) b, MAX(CASE WHEN pc.EnglishProductCategoryName<>'Bikes' THEN 1 ELSE 0 END) nb, COUNT(*) n, SUM(SalesAmount) a
FROM dbo.FactInternetSales f JOIN dbo.DimProduct p ON p.ProductKey=f.ProductKey JOIN dbo.DimProductSubcategory sc ON sc.ProductSubcategoryKey=p.ProductSubcategoryKey JOIN dbo.DimProductCategory pc ON pc.ProductCategoryKey=sc.ProductCategoryKey
WHERE (f.OrderDateKey/100)%100 BETWEEN 7 AND 11 AND f.OrderDateKey/10000 IN(2012,2013) GROUP BY f.OrderDateKey/10000,SalesOrderNumber)
SELECT y, CASE WHEN b=1 AND nb=0 THEN 'bike only' WHEN b=1 THEN 'bike + other' ELSE 'no bike' END k, COUNT(*), SUM(n), CAST(SUM(a) AS bigint) FROM o GROUP BY y, CASE WHEN b=1 AND nb=0 THEN 'bike only' WHEN b=1 THEN 'bike + other' ELSE 'no bike' END ORDER BY 1,2;

-- B9 first internet order date by category
SELECT pc.EnglishProductCategoryName, MIN(OrderDateKey), MAX(OrderDateKey) FROM dbo.FactInternetSales f JOIN dbo.DimProduct p ON p.ProductKey=f.ProductKey JOIN dbo.DimProductSubcategory sc ON sc.ProductSubcategoryKey=p.ProductSubcategoryKey JOIN dbo.DimProductCategory pc ON pc.ProductCategoryKey=sc.ProductCategoryKey GROUP BY pc.EnglishProductCategoryName;

-- C1 territory country|ch|currencies(lines)
WITH s AS (SELECT 'I' ch,SalesTerritoryKey t,CurrencyKey c FROM dbo.FactInternetSales UNION ALL SELECT 'R',SalesTerritoryKey,CurrencyKey FROM dbo.FactResellerSales),
g AS (SELECT tr.SalesTerritoryCountry co, s.ch, cu.CurrencyAlternateKey cc, COUNT(*) n FROM s JOIN dbo.DimSalesTerritory tr ON tr.SalesTerritoryKey=s.t JOIN dbo.DimCurrency cu ON cu.CurrencyKey=s.c GROUP BY tr.SalesTerritoryCountry,s.ch,cu.CurrencyAlternateKey)
SELECT co,ch,STRING_AGG(cc+' '+CAST(n AS varchar(10)),', ') WITHIN GROUP (ORDER BY n DESC) FROM g GROUP BY co,ch ORDER BY co,ch;

-- C2 reseller undiscounted product+month combos sold in 2+ currencies | with identical unit price
WITH x AS (SELECT ProductKey,OrderDateKey/100 m,COUNT(DISTINCT CurrencyKey) c,COUNT(DISTINCT UnitPrice) p FROM dbo.FactResellerSales WHERE DiscountAmount=0 GROUP BY ProductKey,OrderDateKey/100)
SELECT COUNT(*),SUM(CASE WHEN p=1 THEN 1 ELSE 0 END) FROM x WHERE c>1;

-- C3 product key sold in several currencies: internet unitprice distinct max
SELECT MAX(p), MAX(c) FROM (SELECT COUNT(DISTINCT UnitPrice) p, COUNT(DISTINCT CurrencyKey) c FROM dbo.FactInternetSales GROUP BY ProductKey) x;

-- C4 rates for used currencies code|rows|min date|max date|min avg|max avg
SELECT c.CurrencyAlternateKey,COUNT(*),MIN(r.DateKey),MAX(r.DateKey),CAST(MIN(r.AverageRate) AS decimal(9,4)),CAST(MAX(r.AverageRate) AS decimal(9,4)) FROM dbo.FactCurrencyRate r JOIN dbo.DimCurrency c ON c.CurrencyKey=r.CurrencyKey WHERE c.CurrencyAlternateKey IN('USD','AUD','CAD','DEM','FRF','GBP','EUR') GROUP BY c.CurrencyAlternateKey ORDER BY 1;

-- C5 extended properties mentioning currency/amount/cost; org currencies
SELECT ISNULL(OBJECT_NAME(major_id),'(db)'), name, LEFT(CAST(value AS nvarchar(200)),160) FROM sys.extended_properties WHERE CAST(value AS nvarchar(4000)) LIKE '%currenc%' OR CAST(value AS nvarchar(4000)) LIKE '%USD%' OR CAST(value AS nvarchar(4000)) LIKE '%dollar%';
SELECT 'extended properties total', COUNT(*) FROM sys.extended_properties;
SELECT 'org', c.CurrencyAlternateKey, COUNT(*) FROM dbo.DimOrganization o JOIN dbo.DimCurrency c ON c.CurrencyKey=o.CurrencyKey GROUP BY c.CurrencyAlternateKey;

-- D1 ch|rows|distinct order+line|distinct orders|min order|max order|lines per order max|line number gaps
SELECT 'I',COUNT(*),COUNT(DISTINCT CONCAT(SalesOrderNumber,'|',SalesOrderLineNumber)),COUNT(DISTINCT SalesOrderNumber),MIN(SalesOrderNumber),MAX(SalesOrderNumber),MAX(SalesOrderLineNumber),(SELECT COUNT(*) FROM (SELECT SalesOrderNumber FROM dbo.FactInternetSales GROUP BY SalesOrderNumber HAVING MAX(SalesOrderLineNumber)<>COUNT(*)) g) FROM dbo.FactInternetSales;
SELECT 'R',COUNT(*),COUNT(DISTINCT CONCAT(SalesOrderNumber,'|',SalesOrderLineNumber)),COUNT(DISTINCT SalesOrderNumber),MIN(SalesOrderNumber),MAX(SalesOrderNumber),MAX(SalesOrderLineNumber),(SELECT COUNT(*) FROM (SELECT SalesOrderNumber FROM dbo.FactResellerSales GROUP BY SalesOrderNumber HAVING MAX(SalesOrderLineNumber)<>COUNT(*)) g) FROM dbo.FactResellerSales;
SELECT 'overlap', COUNT(*) FROM (SELECT SalesOrderNumber FROM dbo.FactInternetSales INTERSECT SELECT SalesOrderNumber FROM dbo.FactResellerSales) x;

-- D2 dim|rows|distinct surrogate|distinct business|null business|duplicate names
SELECT 'Customer',COUNT(*),COUNT(DISTINCT CustomerKey),COUNT(DISTINCT CustomerAlternateKey),SUM(CASE WHEN CustomerAlternateKey IS NULL THEN 1 ELSE 0 END),COUNT(*)-COUNT(DISTINCT CONCAT(FirstName,'|',MiddleName,'|',LastName)) FROM dbo.DimCustomer;
SELECT 'Reseller',COUNT(*),COUNT(DISTINCT ResellerKey),COUNT(DISTINCT ResellerAlternateKey),SUM(CASE WHEN ResellerAlternateKey IS NULL THEN 1 ELSE 0 END),COUNT(*)-COUNT(DISTINCT ResellerName) FROM dbo.DimReseller;

-- D3 common column type/nullability differences column|internet|reseller
SELECT i.name, TYPE_NAME(i.user_type_id)+'('+CAST(i.max_length AS varchar)+')'+CASE WHEN i.is_nullable=1 THEN ' null' ELSE ' not null' END, TYPE_NAME(r.user_type_id)+'('+CAST(r.max_length AS varchar)+')'+CASE WHEN r.is_nullable=1 THEN ' null' ELSE ' not null' END
FROM sys.columns i JOIN sys.columns r ON r.name=i.name AND r.object_id=OBJECT_ID('dbo.FactResellerSales') WHERE i.object_id=OBJECT_ID('dbo.FactInternetSales') AND (i.user_type_id<>r.user_type_id OR i.max_length<>r.max_length OR i.is_nullable<>r.is_nullable);
SELECT 'column counts', (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.FactInternetSales')), (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.FactResellerSales'));
SELECT 'shared products', COUNT(*) FROM (SELECT ProductKey FROM dbo.FactInternetSales INTERSECT SELECT ProductKey FROM dbo.FactResellerSales) x;

-- E1 load/audit-like columns
SELECT OBJECT_NAME(object_id), name FROM sys.columns WHERE OBJECTPROPERTY(object_id,'IsUserTable')=1 AND (name LIKE '%Load%' OR name LIKE '%Modified%' OR name LIKE '%Audit%' OR name LIKE '%Insert%' OR name LIKE '%ETL%' OR name LIKE '%Extract%' OR name LIKE '%Update%');

-- E2 internet dates with no sales inside range
SELECT d.FullDateAlternateKey, DATENAME(weekday,d.FullDateAlternateKey) FROM dbo.DimDate d WHERE d.DateKey BETWEEN 20101229 AND 20140128 AND NOT EXISTS(SELECT 1 FROM dbo.FactInternetSales f WHERE f.OrderDateKey=d.DateKey);

-- E3 month-end as-of | reseller posting dates: R12M CY | R12M PY ; FYTD months CY|CY postings|PY postings
WITH a AS (SELECT DISTINCT EOMONTH(FullDateAlternateKey) e FROM dbo.DimDate WHERE FullDateAlternateKey BETWEEN '20121201' AND '20131130'),
r AS (SELECT DISTINCT CAST(OrderDate AS date) d FROM dbo.FactResellerSales),
w AS (SELECT e, DATEFROMPARTS(YEAR(e)-CASE WHEN MONTH(e)>=7 THEN 0 ELSE 1 END,7,1) fs FROM a)
SELECT CONVERT(char(10),e,120),
 (SELECT COUNT(*) FROM r WHERE d>EOMONTH(e,-12) AND d<=e),
 (SELECT COUNT(*) FROM r WHERE d>EOMONTH(e,-24) AND d<=EOMONTH(e,-12)),
 DATEDIFF(month,fs,e)+1,
 (SELECT COUNT(*) FROM r WHERE d>=fs AND d<=e),
 (SELECT COUNT(*) FROM r WHERE d>=DATEADD(year,-1,fs) AND d<=EOMONTH(e,-12))
FROM w ORDER BY e;
```

### Displaced posting queries (section 11.6)

```sql
-- F1 reseller posting dates: date|orders|net sales
SELECT CONVERT(char(10),OrderDate,120), COUNT(DISTINCT SalesOrderNumber), CAST(SUM(SalesAmount) AS bigint) FROM dbo.FactResellerSales GROUP BY OrderDate ORDER BY OrderDate;
-- F2 selectable dates whose PY window holds a 1st-of-month batch belonging to the month before the window
-- period|first affected|last affected|affected dates|min and max extra amount|min and max pct of rest of PY
WITH a AS (SELECT FullDateAlternateKey d FROM dbo.DimDate WHERE FullDateAlternateKey BETWEEN '20121231' AND '20131130'),
r AS (SELECT CAST(OrderDate AS date) d, SUM(SalesAmount) v FROM dbo.FactResellerSales GROUP BY OrderDate),
w AS (SELECT a.d, p.period, p.s, DATEADD(year,-1,a.d) e FROM a CROSS APPLY (VALUES
 ('MTD', DATEFROMPARTS(YEAR(a.d)-1,MONTH(a.d),1)),
 ('QTD', DATEFROMPARTS(YEAR(a.d)-1,(MONTH(a.d)-1)/3*3+1,1)),
 ('YTD calendar', DATEFROMPARTS(YEAR(a.d)-1,1,1)),
 ('YTD fiscal', DATEFROMPARTS(YEAR(a.d)-1-CASE WHEN MONTH(a.d)>=7 THEN 0 ELSE 1 END,7,1)),
 ('R12M', DATEADD(day,1,DATEADD(year,-2,a.d)))) p(period,s)),
x AS (SELECT w.period, w.d,
 ISNULL(SUM(CASE WHEN DAY(r.d)=1 AND DATEADD(month,-1,r.d)<DATEFROMPARTS(YEAR(w.s),MONTH(w.s),1) THEN r.v END),0) extra, SUM(r.v) total
 FROM w LEFT JOIN r ON r.d BETWEEN w.s AND w.e GROUP BY w.period, w.d)
SELECT period, CONVERT(char(10),MIN(d),120), CONVERT(char(10),MAX(d),120), COUNT(*), CAST(MIN(extra) AS bigint), CAST(MAX(extra) AS bigint), CAST(MIN(100*extra/NULLIF(total-extra,0)) AS decimal(6,1)), CAST(MAX(100*extra/NULLIF(total-extra,0)) AS decimal(6,1))
FROM x WHERE extra>0 GROUP BY period ORDER BY period;
-- F3 month-end effective dates: affected comparisons|date|period|PY recorded|extra
WITH a AS (SELECT DISTINCT EOMONTH(FullDateAlternateKey) d FROM dbo.DimDate WHERE FullDateAlternateKey BETWEEN '20121231' AND '20131130'),
r AS (SELECT CAST(OrderDate AS date) d, SUM(SalesAmount) v FROM dbo.FactResellerSales GROUP BY OrderDate),
w AS (SELECT a.d, p.period, p.s, EOMONTH(a.d,-12) e FROM a CROSS APPLY (VALUES
 ('YTD fiscal', DATEFROMPARTS(YEAR(a.d)-1-CASE WHEN MONTH(a.d)>=7 THEN 0 ELSE 1 END,7,1)),
 ('R12M', DATEADD(day,1,EOMONTH(a.d,-24)))) p(period,s))
SELECT CONVERT(char(10),w.d,120), w.period, CAST(SUM(r.v) AS bigint), CAST(SUM(CASE WHEN DAY(r.d)=1 AND DATEADD(month,-1,r.d)<w.s THEN r.v END) AS bigint)
FROM w JOIN r ON r.d BETWEEN w.s AND w.e GROUP BY w.d,w.period HAVING SUM(CASE WHEN DAY(r.d)=1 AND DATEADD(month,-1,r.d)<w.s THEN r.v END)>0 ORDER BY w.period,w.d;
-- F4 same-calendar-date MTD, selectable dates: dates|CY only|PY only|both|neither|CY holds only part of its month
WITH a AS (SELECT FullDateAlternateKey d FROM dbo.DimDate WHERE FullDateAlternateKey BETWEEN '20121231' AND '20131130'),
r AS (SELECT DISTINCT CAST(OrderDate AS date) d FROM dbo.FactResellerSales),
f AS (SELECT a.d,
 (SELECT COUNT(*) FROM r WHERE r.d BETWEEN DATEFROMPARTS(YEAR(a.d),MONTH(a.d),1) AND a.d) cy,
 (SELECT COUNT(*) FROM r WHERE r.d BETWEEN DATEFROMPARTS(YEAR(a.d)-1,MONTH(a.d),1) AND DATEADD(year,-1,a.d)) py,
 (SELECT COUNT(*) FROM r WHERE r.d BETWEEN DATEFROMPARTS(YEAR(a.d),MONTH(a.d),1) AND EOMONTH(a.d)) m FROM a)
SELECT COUNT(*), SUM(CASE WHEN cy>0 AND py=0 THEN 1 ELSE 0 END), SUM(CASE WHEN cy=0 AND py>0 THEN 1 ELSE 0 END), SUM(CASE WHEN cy>0 AND py>0 THEN 1 ELSE 0 END), SUM(CASE WHEN cy=0 AND py=0 THEN 1 ELSE 0 END), SUM(CASE WHEN cy>0 AND cy<m THEN 1 ELSE 0 END) FROM f;
-- F5 leap day: Feb 2012 reseller sales dated 29th, lost if PY for 2013-02-28 stops at 2012-02-28
SELECT CAST(SUM(SalesAmount) AS bigint) FROM dbo.FactResellerSales WHERE OrderDateKey=20120229;
```
