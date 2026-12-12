// Static check: the Customer Snapshot measures must not depend (transitively) on the reporting window.
// Fails if any reaches Param_ReportingPeriod, Param_TrendType, Dim_Date, Calc_Comparison or Fact_Sales.
const fs=require('fs');
const f=process.argv[2]||'powerbi/AdventureWorks Sales.SemanticModel/definition/tables/%2AMeasures.tmdl';
const t=fs.readFileSync(f,'utf8').replace(/\r/g,'');
const defs={};
const re=/^\tmeasure ('(?:[^']|'')+'|[^\s=]+) =([\s\S]*?)(?=^\t(?:\/\/\/|measure |column |partition )|\n\n\t(?:\/\/\/|measure))/gm;
for(const m of t.matchAll(/^\tmeasure ('(?:[^']|'')+'|[^\s=]+) =([^\n]*\n(?:\t\t\t[^\n]*\n|\n(?=\t\t\t))*)/gm))defs[m[1].replace(/^'|'$/g,'')]=m[2];
const roots=['Customer Snapshot Date','Observed Customers','Inactive Customers','Inactive Customer Share %','Observed Net Sales to Date','Observed Gross Profit to Date','Observed Net Sales Share %','Observed Gross Profit Share %','Customer Snapshot Context','Customer Value Group Notes','Lifecycle Selected Value','Lifecycle Heatmap Color','Lifecycle Cell Notes','Lifecycle Net Sales','Lifecycle Gross Profit'];
const banned=['Param_ReportingPeriod','Param_TrendType','Dim_Date','Calc_Comparison','Fact_Sales','Dim_Order','Param_CalendarType'];
let bad=0;const seen=new Set();
function walk(n,path){if(seen.has(n))return;seen.add(n);const d=defs[n];if(d===undefined){console.log('  ?? no definition found:',n);bad++;return}
 for(const b of banned)if(d.includes(b)){console.log('  VIOLATION',path.concat(n).join(' > '),'->',b);bad++}
 for(const m of d.matchAll(/\[([^\]]+)\]/g)){const r=m[1];if(defs[r]!==undefined&&!/^[A-Z]\w*\[/.test(r))walk(r,path.concat(n))}}
for(const r of roots)walk(r,[]);
console.log('measures scanned',seen.size,'violations',bad);
console.log([...seen].join(', '));
process.exit(bad?1:0);
