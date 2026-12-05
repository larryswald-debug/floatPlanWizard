(() => {
  'use strict';
  const root = document.getElementById('trackingMonitor');
  if (!root) return;
  const ui = Object.fromEntries([...root.querySelectorAll('[data-ui]')].map(el => [el.dataset.ui, el]));
  const endpoint = new URL(root.dataset.endpoint, location.href);
  if (endpoint.origin !== location.origin) return;
  const state = {
    view: 'allMessages', page: 1, pageSize: 50, sort: 'received', direction: 'desc',
    timezone: 'UTC', chartMode: 'incomingTransmissions', filters: {}, anchor: '', asOf: '',
    totalPages: 0, detail: null, detailResult: null, loaded: false, live: true, paused: false,
    interval: 15, failures: 0, authLost: false
  };

  const reportSeries = [
    {key: "companionAutomatic", label: "Companion — Automatic", color: "#65b5ff"},
    {key: "companionCaptain", label: "Companion — Captain", color: "#5dd8a8"},
    {key: "mainCaptain", label: "Main App — Captain", color: "#b8a9ff"},
    {key: "arrivals", label: "Arrivals", color: "#f2bd69"},
    {key: "other", label: "Unknown / Other", color: "#a6b3c0"}
  ];
  const mainMetrics = [
    ["Incoming Transmissions", "INCOMINGTRANSMISSIONS"],
    ["Automatic Tracking Requests", "AUTOMATICTRACKINGREQUESTS"],
    ["Accepted GPS Items", "ACCEPTEDGPSITEMS"],
    ["Accepted Captain Check-Ins", "ACCEPTEDCAPTAINCHECKINS"],
    ["Duplicate Items", "DUPLICATEITEMS"],
    ["Rejected / Failed Items", "REJECTEDFAILEDITEMS"]
  ];
  const extraMetrics = [
    ["Submitted GPS items", "SUBMITTEDGPSITEMS"], ["Captain submission attempts", "CAPTAINSUBMISSIONATTEMPTS"],
    ["Arrival submissions", "ARRIVALSUBMISSIONS"], ["Partial requests", "PARTIALREQUESTS"],
    ["Rejected requests", "REJECTEDREQUESTS"], ["Failed requests", "FAILEDREQUESTS"],
    ["Unfinished requests", "UNFINISHEDREQUESTS"], ["Completed unknown requests", "COMPLETEDUNKNOWNREQUESTS"]
  ];
  const eventLabels = {
    MAIN_APP:"Main app", COMPANION_APP:"Companion", CAPTAIN_INITIATED:"Captain initiated",
    AUTOMATIC:"Automatic", CAPTAIN_CHECKIN:"Captain check-in", GPS_BATCH:"GPS batch",
    GPS_SAMPLE:"GPS sample", ARRIVAL:"Arrival", UNKNOWN:"Unknown", ACCEPTED:"Accepted",
    DUPLICATE:"Duplicate", PARTIAL:"Partial", REJECTED:"Rejected", FAILED:"Failed",
    RETAINED:"Retained", NO_LINK:"No linked position", UNAVAILABLE:"Unavailable",
    UNFINISHED:"Unknown · unfinished", FINALIZED_UNKNOWN:"Unknown · finalized"
  };
  const reportFormatters = new Map();
  const countFormat = new Intl.NumberFormat("en-US");

  function monitorElement(tag, text, className) {
    const el = document.createElement(tag);
    if (text != null) el.textContent = text;
    if (className) el.className = className;
    return el;
  }

  function reportValue(value, missing = "—") {
    return value == null || value === "" ? missing : String(value);
  }

  function reportCount(value) {
    return value == null || value === "" ? "—" : countFormat.format(value);
  }

  function reportLabel(value) {
    return eventLabels[value] || reportValue(value);
  }

  function valueWithUnit(value, unit) {
    return value == null || value === "" ? "—" : String(value) + " " + unit;
  }

  function reportMillis(raw) {
    if (typeof raw === "number") return raw;
    if (!raw) return NaN;
    // MySQL boundaries are unzoned UTC text. The remainder of the wire dates are ISO instants.
    let value = String(raw);
    if (/^\d{4}-\d\d-\d\d /.test(value)) value = value.replace(" ", "T") + "Z";
    value = value.replace(/(\.\d{3})\d+(?=Z$)/, "$1");
    return Date.parse(value);
  }

  function reportTime(raw, style = "stamp", zone = state.timezone) {
    const ms = reportMillis(raw);
    if (!Number.isFinite(ms)) return "—";
    const key = style + "|" + zone;
    if (!reportFormatters.has(key)) {
      const opts = {timeZone:zone};
      if (style !== "axisClock") Object.assign(opts, {month:"short", day:"numeric"});
      if (style === "stamp") opts.year = "numeric";
      if (style !== "axisDay") Object.assign(opts, {hour:"2-digit", minute:"2-digit", hourCycle:"h23"});
      if (style === "stamp") Object.assign(opts, {second:"2-digit", timeZoneName:"short"});
      if (style === "axisClock") opts.timeZoneName = "short";
      reportFormatters.set(key, new Intl.DateTimeFormat("en-US",opts));
    }
    return reportFormatters.get(key).format(ms);
  }

  function reportDefinitions(pairs, className) {
    const dl = monitorElement("dl", null, className);
    for (const [label, value] of pairs) {
      const entry = monitorElement("div");
      entry.append(monitorElement("dt", label), monitorElement("dd", reportValue(value)));
      dl.append(entry);
    }
    return dl;
  }

  function renderHealth(health = {}) {
    const recording = health.RECORDINGENABLED === true ? "Enabled" : health.RECORDINGENABLED === false ? "Disabled" : "Unknown";
    const storage = {AVAILABLE:"Available",SCHEMA_UNAVAILABLE:"Missing audit schema",STORAGE_UNAVAILABLE:"Unavailable"}[health.STORAGE] || "Unknown";
    const panel = reportDefinitions([
      ["Recording", recording], ["Storage", storage],
      ["Retained requests", reportCount(health.RETAINEDREQUESTS)], ["Retained items", reportCount(health.RETAINEDITEMS)],
      ["Unfinished", reportCount(health.UNFINISHEDREQUESTS)],
      ["Last received", reportTime(health.LASTRECEIVEDATUTC)], ["Last finalized", reportTime(health.LASTFINALIZEDATUTC)],
      ["Oldest retained", reportTime(health.OLDESTRETAINEDATUTC)], ["Retention", valueWithUnit(health.RETENTIONDAYS,"days")],
      ["Last maintenance", reportLabel(health.LASTMAINTENANCERESULT || "UNKNOWN")]
    ],"tm-health-grid");
    const obs = health.PROCESSOBSERVATIONS || [];
    const diagnostic = reportDefinitions([
      ["Historical coverage", "Unknown"],
      ["Recording issues", observationText(obs.filter(row => row.CODE !== "SUPPRESSED"))],
      ["Suppression", observationText(obs.filter(row => row.CODE === "SUPPRESSED"))]
    ],"tm-secondary-grid");
    ui.health.replaceChildren(panel, diagnostic);
    if (recording === "Disabled") ui.health.append(monitorElement("p",
      "Recording is disabled. Retained transmissions remain available.","tm-chart-caption"));
  }

  function observationText(observations) {
    if (!observations.length) return "Unknown";
    return observations.map(row => row.CODE + " · " + reportCount(row.OBSERVEDCOUNT) +
      " observed in this process since " + reportTime(row.WINDOWSTARTEDATEPOCHMS)).join(" / ");
  }

  function renderMetrics(summary = {}) {
    const cards = document.createDocumentFragment();
    for (const [label, key] of mainMetrics) {
      const card = monitorElement("div",null,"tm-metric");
      card.dataset.metric = key;
      card.append(monitorElement("span",label),monitorElement("strong",reportCount(summary[key])));
      cards.append(card);
    }
    ui.cards.replaceChildren(cards);
    ui.secondary.replaceChildren(reportDefinitions(extraMetrics.map(([label,key]) =>
      [label,reportCount(summary[key])]),"tm-secondary-grid"));
  }

  function renderBreakdown(rows) {
    ui.breakdown.replaceChildren();
    for (const series of reportSeries) {
      const row = rows.find(entry => entry.CATEGORY === series.key);
      const button = monitorElement("button",null,"tm-breakdown-item");
      button.type = "button";
      button.dataset.category = series.key;
      button.setAttribute("aria-pressed", String(state.filters.category === series.key));
      const outcomes = [["ACCEPTEDREQUESTS","accepted"],["DUPLICATEREQUESTS","duplicate"],["PARTIALREQUESTS","partial"],
        ["REJECTEDREQUESTS","rejected"],["FAILEDREQUESTS","failed"],["UNFINISHEDREQUESTS","unfinished"],
        ["COMPLETEDUNKNOWNREQUESTS","finalized unknown"]];
      const summary = row ? outcomes.filter(([key]) => Number(row[key])>0)
        .map(([key,label]) => reportCount(row[key])+" "+label).join(" · ") : "";
      button.append(monitorElement("span", series.label), monitorElement("strong",reportCount(row?.REQUESTCOUNT)),
        monitorElement("small", summary || (row ? "No matching requests" : "Unavailable")));
      ui.breakdown.append(button);
    }
  }

  function chartSvgElement(name, attrs) {
    const element = document.createElementNS("http://www.w3.org/2000/svg",name);
    for (const [attr,val] of Object.entries(attrs)) element.setAttribute(attr,String(val));
    return element;
  }

  function nextDayInZone(midnight, zone) {
    const candidate = midnight + 86400000;
    if (zone === "UTC") return candidate;
    // One calendar day in New York can span 23 or 25 hours at the DST transitions.
    const parts = new Intl.DateTimeFormat("en-US",{timeZone:zone,hour:"2-digit",hourCycle:"h23"}).formatToParts(candidate);
    const hour = Number(parts.find(p => p.type === "hour").value);
    return candidate + (hour === 23 ? 1 : -hour) * 3600000;
  }

  function renderChart(chart) {
    ui.chart.replaceChildren();
    if (!chart) { ui.chart.append(monitorElement("p","Activity unavailable.","tm-chart-caption")); return; }
    const gps = state.chartMode === "submittedGpsItems";
    const source = gps ? chart.SUBMITTEDGPSITEMS : chart.INCOMINGTRANSMISSIONS;
    const unit = gps ? "GPS items" : "transmissions";
    const zone = chart.TIMEZONE;
    const step = chart.GROUPING === "minute" ? 60000 : 3600000;
    const daily = chart.GROUPING === "day";
    const start = reportMillis(chart.RANGESTARTUTC);
    const end = reportMillis(chart.RANGEENDUTC);
    if (!Array.isArray(source) || !Number.isFinite(start) || !Number.isFinite(end) || end <= start) {
      ui.chart.append(monitorElement("p","Activity unavailable.","tm-chart-caption"));
      return;
    }
    const observed = new Map();
    for (const row of source) {
      const id = reportMillis(row.BUCKETUTC);
      if (!observed.has(id)) observed.set(id,new Map());
      observed.get(id).set(row.CATEGORY,Number(row.OBSERVEDCOUNT));
    }
    const bins = [];
    for (let ms=daily ? start : Math.floor(start/step)*step; ms<end; ms=daily ? nextDayInZone(ms,zone) : ms+step) {
      const counts=reportSeries.map(s => observed.get(ms)?.get(s.key) || 0);
      bins.push({ms,counts,total:counts.reduce((a,b) => a+b,0)});
    }
    const peak = Math.max(0,...bins.map(b=>b.total));
    const total = bins.reduce((n,b)=>n+b.total,0);
    const caption = monitorElement("p",reportCount(total)+" recorded "+unit+" · "+chart.GROUPING+" intervals · "+zone,"tm-chart-caption");
    const svg = chartSvgElement("svg",{viewBox:"0 0 900 92",preserveAspectRatio:"none",class:"tm-chart-svg",
      role:"group","aria-label":"Recorded "+unit+" per "+chart.GROUPING+". Maximum "+peak+" per interval."});
    const floor=86, height=78, lane=900/bins.length;
    for (const y of [floor-height,floor-height/2,floor]) {
      svg.append(chartSvgElement("line",{x1:0,x2:900,y1:y,y2:y,stroke:"#526375","stroke-opacity":0.45}));
    }
    bins.forEach((bin,i)=>{
      const title = reportTime(bin.ms,"stamp",zone)+" · "+reportCount(bin.total)+" recorded "+unit +
        (bin.total ? "\n"+reportSeries.map((s,j)=>s.label+" "+reportCount(bin.counts[j])).join("\n") : "");
      const g = chartSvgElement("g",{role:"img","aria-label":title});
      if (bin.total) g.setAttribute("tabindex","0");
      const svgTitle=chartSvgElement("title",{}); svgTitle.textContent=title;g.append(svgTitle);
      const w=Math.min(lane*0.82,90), x=lane*(i+0.5)-w/2;
      g.append(chartSvgElement("rect",{x:i*lane,y:0,width:lane,height:floor,fill:"transparent"}));
      let y=floor;
      bin.counts.forEach((n,j)=>{
        if (!n) return;
        const h=n/Math.max(1,peak)*height;y-=h;
        g.append(chartSvgElement("rect",{x,y,width:w,height:h,fill:reportSeries[j].color}));
      });
      svg.append(g);
    });
    const labels=monitorElement("div",null,"tm-chart-axis");
    const axisFormat=daily ? "axisDay" : "axisClock";
    labels.append(monitorElement("span",reportTime(start,axisFormat,zone)), monitorElement("span",reportTime(end,axisFormat,zone)));
    const legend=monitorElement("div",null,"tm-chart-legend");
    for(const series of reportSeries){
      const entry=monitorElement("span");
      const marker=monitorElement("i",null,"tm-chart-dot");marker.style.backgroundColor=series.color;marker.setAttribute("aria-hidden","true");
      entry.append(marker,document.createTextNode(series.label));legend.append(entry);
    }
    ui.chart.append(caption,svg,labels,legend,monitorElement("small",
      "Empty intervals have no retained observations. Historical recording coverage is unknown.","tm-chart-caption"));
  }

  function renderOverview(data) {
    renderHealth(data.HEALTH);
    renderMetrics(data.SUMMARY);
    renderChart(data.CHART);
    renderBreakdown(data.BREAKDOWN || []);
  }

  function displayIdentity(name,id) {
    return name || (id ? "ID "+id : "—");
  }

  function stackedCell(primary,secondary) {
    const box=monitorElement("span",reportValue(primary));
    if (secondary && secondary !== "—") box.append(monitorElement("small",secondary,"tm-cell-sub"));
    return box;
  }

  function outcomeMark(key,unknownState) {
    const tag=monitorElement("span",reportLabel(unknownState || key),"tm-outcome");
    tag.dataset.tone=({ACCEPTED:"good",REJECTED:"bad",FAILED:"bad",PARTIAL:"warn",DUPLICATE:"warn"})[key] || "muted";
    return tag;
  }

  function requestButton(row) {
    const btn=monitorElement("button","Details","tm-table-details");
    btn.type="button";btn.dataset.request=row.REQUESTID;
    if (row.ITEMID) btn.dataset.item=row.ITEMID;
    btn.setAttribute("aria-label",row.ITEMID ? "Details for GPS item "+row.ITEMID : "Details for transmission "+row.REQUESTID);
    return btn;
  }

  function ageText(ms) {
    if (ms == null || ms==="") return "—";
    return valueWithUnit(Number(ms)/1000,"s");
  }

  function locationText(item) {
    if (item.LATITUDE!=null && item.LONGITUDE!=null) return item.LATITUDE+"°, "+item.LONGITUDE+"°";
    return reportLabel(item.POSITIONSTATE);
  }

  function renderList(list) {
    const gps=state.view==="gpsPositions";
    const columns=[
      ["Received","received", row=>reportTime(row.RECEIVEDATUTC)],
      ["Captain / vessel","captain",row=>stackedCell(displayIdentity(row.CAPTAINNAME,row.CAPTAINID),displayIdentity(row.VESSELNAME,row.VESSELID))],
      ["Float plan","floatPlan",row=>displayIdentity(row.FLOATPLANNAME,row.FLOATPLANID)]
    ];
    if(gps) columns.push(
      ["Acquired","captured",row=>reportTime(row.ACQUIREDATUTC)],
      ["Age at receipt","age",row=>ageText(row.ACQUISITIONAGEMS)],
      ["Position",null,row=>locationText(row)],
      ["Disposition","disposition",row=>outcomeMark(row.DISPOSITION)]
    );
    else columns.push(
      ["Application / method","application",row=>stackedCell(reportLabel(row.APPLICATIONSOURCE),reportLabel(row.TRACKINGMETHOD))],
      ["Event","eventCategory",row=>reportLabel(row.EVENTCATEGORY)],
      ["Items","itemCount",row=>reportCount(row.SUBMITTEDITEMS)],
      ["Processing","durationMs",row=>valueWithUnit(row.PROCESSINGMS,"ms")],
      ["Result","outcome",row=>outcomeMark(row.REQUESTOUTCOME,row.UNKNOWNSTATE)]
    );
    columns.push(["Details",null,requestButton]);
    const heading=monitorElement("tr");
    for(const [label,sort] of columns){
      const th=monitorElement("th");th.scope="col";
      if(sort){
        const button=monitorElement("button",label);button.type="button";button.dataset.sort=sort;
        const current=String(state.filters.sort || state.sort || "received").toLowerCase()===sort.toLowerCase();
        if(current) {
          const asc=(state.filters.direction || state.direction || "desc")==="asc";
          th.setAttribute("aria-sort",asc ? "ascending" : "descending");
          button.append(document.createTextNode(asc ? " ↑" : " ↓"));
        }
        th.append(button);
      } else th.textContent=label;
      heading.append(th);
    }
    ui.tableHead.replaceChildren(heading);
    const body=document.createDocumentFragment();
    for(const row of list.ROWS || []){
      const tr=monitorElement("tr");
      for(const column of columns){
        const td=monitorElement("td");const value=column[2](row);
        if(value instanceof Node) td.append(value);else td.textContent=reportValue(value);
        tr.append(td);
      }
      body.append(tr);
    }
    ui.tableBody.replaceChildren(body);
    ui.empty.hidden=(list.ROWS || []).length>0;
    ui.empty.textContent=list.TOTAL>0 ? "No records on this page." :
      gps ? "No matching recorded GPS items." : "No matching recorded transmissions.";
  }

  function detailSection(container,title,pairs) {
    container.append(monitorElement("h3",title),reportDefinitions(pairs,"tm-detail-grid"));
  }

  function itemIdentity(item) {
    return reportValue(item.CLIENTSAMPLEID || item.MOBILESUBMISSIONID || item.WEBSUBMISSIONREFERENCE);
  }

  function drillButtons(record,item) {
    const group=monitorElement("div",null,"tm-drills");
    const links=[
      ["Filter by float plan","floatPlanId",record.FLOATPLANID],
      ["Filter by device","deviceId",record.DEVICEID],
      ["Filter by tracking session","trackingSessionId",record.TRACKINGSESSIONID],
      ["Other attempts for sample","sampleId",item?.CLIENTSAMPLEID]
    ];
    for(const [label,key,value] of links){
      if(value==null || value==="") continue;
      const b=monitorElement("button",label);
      b.type="button";b.dataset.filter=key;b.dataset.value=String(value);group.append(b);
    }
    if(item){
      const b=monitorElement("button","View associated transmission");
      b.type="button";b.dataset.parentRequest=record.REQUESTID;group.append(b);
    }
    return group;
  }

  function renderDetail(detail) {
    ui.detailContent.replaceChildren();
    if (!detail?.FOUND) {
      ui.detailContent.append(monitorElement("p","No matching recorded detail."));
      return;
    }
    const root=document.createDocumentFragment();
    const record=detail.REQUEST;
    const items=detail.ITEMS || [];
    const item=items.find(row => detail.SELECTEDITEMID && String(row.ITEMID)===String(detail.SELECTEDITEMID));
    root.append(monitorElement("h3",item ? "GPS item "+item.ITEMID : "Transmission "+record.REQUESTID));
    root.append(outcomeMark(item ? item.DISPOSITION : record.REQUESTOUTCOME,item ? null : record.UNKNOWNSTATE));
    root.append(drillButtons(record,item));
    if(item) {
      detailSection(root,"GPS position",[
        ["Sample ID",item.CLIENTSAMPLEID],["Item ID",item.ITEMID],["Transmission",record.REQUESTID],
        ["Submitted ordinal",item.ITEMORDINAL],["GPS acquisition",reportTime(item.ACQUIREDATUTC)],
        ["Receipt",reportTime(record.RECEIVEDATUTC)],["Acquisition-to-receipt age",ageText(item.ACQUISITIONAGEMS)],
        ["Position availability",reportLabel(item.POSITIONSTATE)],["Latitude",valueWithUnit(item.LATITUDE,"°")],
        ["Longitude",valueWithUnit(item.LONGITUDE,"°")],["Speed",valueWithUnit(item.SPEEDKNOTS,"kn")],
        ["Course",valueWithUnit(item.COURSEDEGREES,"°")],["GPS accuracy",valueWithUnit(item.ACCURACYMETERS,"m")],
        ["Reason",item.ITEMREASONCODE],["Operational position ID",item.LOCATIONSAMPLEID]
      ]);
    }
    detailSection(root,"Transmission",[
      ["Request ID",record.REQUESTID],["Attempt UUID",record.ATTEMPTUUID],["Application",reportLabel(record.APPLICATIONSOURCE)],
      ["Method",reportLabel(record.TRACKINGMETHOD)],["Event",reportLabel(record.EVENTCATEGORY)],
      ["Captain",displayIdentity(record.CAPTAINNAME,record.CAPTAINID)],["Captain ID",record.CAPTAINID],
      ["Current vessel",displayIdentity(record.VESSELNAME,record.VESSELID)],["Vessel ID",record.VESSELID],
      ["Float plan",displayIdentity(record.FLOATPLANNAME,record.FLOATPLANID)],["Float plan ID",record.FLOATPLANID],
      ["Current plan status",record.CURRENTFLOATPLANSTATUS],["Current monitoring status",record.CURRENTMONITORINGSTATUS],
      ["Device ID",record.DEVICEID],["Current device identifier",record.CURRENTDEVICEIDENTIFIER],
      ["Platform",record.DEVICEPLATFORM],["App version",record.APPVERSION],["Tracking session",record.TRACKINGSESSIONID],
      ["Batch ID",record.BATCHID],["Receipt",reportTime(record.RECEIVEDATUTC)],
      ["Audit insertion",reportTime(record.AUDITINSERTEDATUTC)],["Recorded finalization",reportTime(record.FINALIZEDATUTC)],
      ["Processing duration",valueWithUnit(record.PROCESSINGMS,"ms")],["HTTP status",record.HTTPSTATUS],
      ["Request outcome",reportLabel(record.UNKNOWNSTATE || record.REQUESTOUTCOME)],["Diagnostic reason",record.REASONCODE]
    ]);
    root.append(reportDefinitions([
      ["Submitted items",reportCount(record.SUBMITTEDITEMS)],["Accepted items",reportCount(record.ACCEPTEDITEMS)],
      ["Duplicate items",reportCount(record.DUPLICATEITEMS)],["Rejected items",reportCount(record.REJECTEDITEMS)],
      ["Failed items",reportCount(record.FAILEDITEMS)],["Unknown items",reportCount(record.UNKNOWNITEMS)]
    ],"tm-secondary-grid"));
    root.append(monitorElement("h3","Recorded items"));
    if(!items.length) root.append(monitorElement("p","No retained item records for this transmission."));
    else {
      const wrap=monitorElement("div",null,"tm-detail-items");
      const table=monitorElement("table");
      const head=monitorElement("thead"), hr=monitorElement("tr");
      for(const label of ["Ordinal","Type","Sample / submission ID","Acquired","Device event","Disposition","Reason","Operational references"]){
        const th=monitorElement("th",label);th.scope="col";hr.append(th);
      }
      head.append(hr);table.append(head);
      const body=monitorElement("tbody");
      for(const entry of items){
        const line=monitorElement("tr");
        if (item && entry.ITEMID===item.ITEMID) {
          line.className="tm-detail-selected";line.setAttribute("aria-current","true");
        }
        const refs=[["GPS",entry.LOCATIONSAMPLEID],["Companion event",entry.COMPANIONEVENTID],
          ["Captain / arrival event",entry.CANONICALEVENTID]].filter(([,id])=>id!=null && id!=="");
        for(const value of [entry.ITEMORDINAL,reportLabel(entry.ITEMTYPE),itemIdentity(entry),reportTime(entry.ACQUIREDATUTC),
          reportTime(entry.DEVICEEVENTATUTC),outcomeMark(entry.DISPOSITION),entry.ITEMREASONCODE,
          refs.length ? refs.map(([label,id])=>label+" "+id).join(" · ") : null]){
          const cell=monitorElement("td");
          if(value instanceof Node) cell.append(value);else cell.textContent=reportValue(value);
          line.append(cell);
        }
        body.append(line);
      }
      table.append(body);wrap.append(table);root.append(wrap);
    }
    ui.detailContent.replaceChildren(root);
  }

  function clearPrivateView() {
    [ui.health,ui.cards,ui.secondary,ui.chart,ui.breakdown,ui.tableHead,ui.tableBody,ui.detailContent,ui.empty]
      .forEach(el=>el.replaceChildren());
    ui.empty.hidden=true;
  }

  function renderUnavailable(health) {
    clearPrivateView();
    renderHealth(health || {});
    renderMetrics({});
    renderChart(null);
    ui.empty.textContent="Transmission audit unavailable.";
    ui.empty.hidden=false;
  }

  const fields = ui.filters.elements;
  let queue = Promise.resolve();
  let pending = 0;
  let generation = 0;
  let reportSerial = 0;
  let detailSerial = 0;
  let timer = 0;
  let activeRequest = null;
  let ended = false;
  let lastChart = null;
  const optionsLoaded = new Set();

  function historical() {
    if (state.filters.dateRange === 'yesterday') return true;
    if (state.filters.dateRange !== 'custom') return false;
    const parts = Object.fromEntries(new Intl.DateTimeFormat('en-US', {
      timeZone: state.timezone, year: 'numeric', month: '2-digit', day: '2-digit'
    }).formatToParts(new Date()).map(part => [part.type, part.value]));
    const today = [parts.year, parts.month, parts.day].join('-');
    return state.filters.dateTo < today || state.filters.dateFrom > today;
  }

  function schedulePoll() {
    clearTimeout(timer);
    if (ended || pending || !state.live || state.paused || state.authLost || document.hidden || historical()) return;
    const delay = Math.min(state.interval * Math.pow(2, Math.min(state.failures, 5)), 300);
    timer = setTimeout(() => loadReport({keep: state.page > 1 || !!state.detail}), delay * 1000);
  }

  // A single request lane keeps timers, lookups, exports and drawer reads from piling up.
  function run(work, {current = () => true, failed = reportError} = {}) {
    const version = generation;
    clearTimeout(timer);
    pending++;
    queue = queue.then(async () => {
      if (ended || state.authLost || version !== generation || !current()) return;
      const controller = new AbortController();
      activeRequest = controller;
      try {
        await work(controller.signal, () => !ended && version === generation && current() && !controller.signal.aborted);
      } catch (err) {
        if (err.name !== 'AbortError' && version === generation && current()) {
          if ([401,403].includes(err.status)) loseAccess();
          else failed(err);
        }
      } finally {
        if (activeRequest === controller) activeRequest = null;
      }
    }).finally(() => { pending--; schedulePoll(); });
    return queue;
  }

  function notice(text) {
    ui.notice.textContent = text;
    ui.notice.hidden = !text;
  }

  function showPaging(list) {
    state.totalPages = list.TOTALPAGES;
    const total = list.TOTAL;
    const first = list.ROWS.length ? (list.PAGE - 1) * list.PAGESIZE + 1 : 0;
    const last = first ? first + list.ROWS.length - 1 : 0;
    const unit = state.view === 'allMessages' ? 'transmissions' : 'GPS items';
    ui.count.textContent = total.toLocaleString() + ' matching ' + unit;
    ui.paging.textContent = total ? first.toLocaleString() + '–' + last.toLocaleString() + ' of ' +
      total.toLocaleString() + ' · Page ' + list.PAGE + ' of ' + list.TOTALPAGES : '0 matching records';
    ui.prev.disabled = state.page <= 1;
    ui.next.disabled = state.page >= list.TOTALPAGES;
  }

  function invalidate() {
    generation++;
    reportSerial++;
    detailSerial++;
    if (activeRequest) activeRequest.abort();
    optionsLoaded.clear();
    for (const list of ui.filters.querySelectorAll('datalist')) list.replaceChildren();
  }

  function loseAccess() {
    invalidate();
    state.authLost = true;
    state.loaded = false;
    lastChart = null;
    state.detail = state.detailResult = null;
    if (ui.drawer.open) ui.drawer.close();
    clearPrivateView();
    ui.filters.reset();
    for (const list of root.querySelectorAll('datalist')) list.replaceChildren();
    state.filters = {};
    ui.activeFilters.replaceChildren();
    ui.count.textContent = '';
    ui.paging.textContent = '';
    ui.newRows.hidden = true;
    ui.export.disabled = ui.prev.disabled = ui.next.disabled = true;
    ui.exportStatus.textContent = '';
    for (const control of root.querySelectorAll('button,input,select')) control.disabled = true;
    ui.status.textContent = 'Access unavailable';
    notice('An active administrator session is required. Sign in and reload this page.');
  }

  function reportError(err) {
    state.failures++;
    ui.status.textContent = state.loaded ? 'Stale data' : 'Refresh failed';
    if (['SCHEMA_UNAVAILABLE','STORAGE_UNAVAILABLE'].includes(err.code)) {
      state.loaded = false;
      lastChart = null;
      renderUnavailable(err.payload?.DATA?.HEALTH || {});
      if (ui.drawer.open) ui.drawer.close();
      ui.count.textContent = ui.paging.textContent = '';
      ui.newRows.hidden = true;
      ui.export.disabled = ui.prev.disabled = ui.next.disabled = true;
      notice('Transmission audit unavailable.');
    } else {
      if (state.loaded && state.totalPages) {
        ui.prev.disabled = state.page <= 1;
        ui.next.disabled = state.page >= state.totalPages;
      }
      notice(err.status === 400 ? 'The selected filters are invalid. Review the filter values and date range.' :
        (state.loaded ? 'Refresh failed. Showing the last successful result.' : 'Unable to load the transmission report.'));
    }
  }

  function selectedFilters() {
    const result = {};
    for (const [name, raw] of new FormData(ui.filters)) {
      const value = String(raw).trim();
      if (name && value && !(name === 'quick' && value === 'allActivity')) result[name] = value;
    }
    return result;
  }

  function parameters(action, {keep = false, extra = {}} = {}) {
    const result = {...state.filters, action, timezone: state.timezone, view: state.view,
      page: state.page, pageSize: state.pageSize, direction: state.direction, sort: state.sort};
    if (keep && state.anchor !== '') { result.anchorId = state.anchor; result.asOfUtc = state.asOf; }
    if (action === 'report' || action === 'chart') result.chartMode = state.chartMode;
    return Object.assign(result, extra);
  }

  async function get(action, opts, signal) {
    const query = parameters(action, opts);
    const headers = {Accept: action === 'export' ? 'text/csv, application/json' : 'application/json'};
    if (query.search && /^[\x20-\x7e]+$/.test(query.search)) {
      headers['X-FPW-Report-Search'] = query.search;
      delete query.search;
    }
    const url = new URL(endpoint);
    url.search = new URLSearchParams(query);
    const response = await fetch(url, {method:'GET', credentials:'same-origin', cache:'no-store',
      mode:'same-origin', referrerPolicy:'no-referrer', redirect:'error', headers, signal});
    if (action === 'export' && response.ok && (response.headers.get('Content-Type') || '').startsWith('text/csv')) {
      return response.blob();
    }
    let payload;
    if ((response.headers.get('Content-Type') || '').includes('json')) payload = await response.json();
    if (!response.ok || !payload?.SUCCESS) {
      const err = new Error('Report request failed');
      Object.assign(err, {status:response.status, code:payload?.CODE, payload});
      throw err;
    }
    return payload.DATA;
  }

  function displayNewRows(n) {
    ui.newRows.hidden = !n;
    ui.newRows.textContent = n ? n.toLocaleString() + ' new ' + (n === 1 ? 'transmission' : 'transmissions') + ' · Show latest' : '';
  }

  function loadReport({keep = false, listOnly = false} = {}) {
    const serial = ++reportSerial;
    ui.status.textContent = state.loaded ? 'Refreshing…' : 'Loading…';
    return run(async (signal, valid) => {
      const action = listOnly && state.loaded ? 'list' : 'report';
      const data = await get(action, {keep}, signal);
      if (!valid()) return;
      state.anchor = String(data.ANCHORID);
      state.asOf = data.ASOFUTC;
      const list = data.LIST;
      if (state.page > 1 && state.page > list.TOTALPAGES) {
        state.page = Math.max(1, list.TOTALPAGES);
        loadReport({keep:true});
        return;
      }
      if (action === 'report') {
        lastChart = data.CHART;
        renderOverview(data);
      }
      renderList(list);
      showPaging(list);
      displayNewRows(data.NEWMATCHINGTRANSMISSIONS || 0);
      state.failures = 0;
      state.loaded = true;
      ui.export.disabled = false;
      notice('');
      const stamp = new Intl.DateTimeFormat('en-US', {timeZone:state.timezone, hour:'2-digit',
        minute:'2-digit',second:'2-digit',timeZoneName:'short'}).format(new Date());
      ui.lastRefresh.textContent = stamp;
      ui.status.textContent = historical() ? 'Historical view' : (state.paused ? 'Paused' : state.live ? 'Current' : 'Manual refresh');
      if (state.detail && ui.drawer.open && state.detailResult?.REQUEST?.UNKNOWNSTATE === 'UNFINISHED') {
        readDetail(state.detail, false);
      }
    }, {current: () => serial === reportSerial});
  }

  function closeDetail() {
    state.detail = null;
    state.detailResult = null;
    detailSerial++;
    if (ui.drawer.open) ui.drawer.close();
  }

  function readDetail(target, opening = true) {
    const serial = ++detailSerial;
    state.detail = target;
    if (opening) {
      state.detailResult = null;
      ui.detailContent.textContent = 'Loading recorded detail…';
      if (!ui.drawer.open) ui.drawer.showModal();
    }
    const extra = {requestId:target.request};
    if (target.item) extra.itemId = target.item;
    return run(async (signal, valid) => {
      const data = await get(target.item ? 'itemDetail' : 'detail', {keep:true,extra}, signal);
      if (!valid()) return;
      state.detailResult = data.DETAIL;
      renderDetail(data.DETAIL);
    }, {current:() => serial === detailSerial && ui.drawer.open, failed:err => {
      ui.detailContent.textContent = err.status === 404 ? 'This detail is no longer available in the current report.'
        : 'Recorded detail could not be refreshed.';
    }});
  }

  function syncDates() {
    const custom = fields.namedItem('dateRange').value === 'custom';
    for (const label of ui.filters.querySelectorAll('[data-custom-date]')) label.hidden = !custom;
    for (const name of ['dateFrom','dateTo']) {
      fields.namedItem(name).disabled = !custom;
      fields.namedItem(name).required = custom;
    }
  }

  function describeFilters() {
    const pieces = [];
    for (const [key,value] of Object.entries(state.filters)) {
      if (key === 'category') {
        const series = reportSeries.find(item => item.key === value);
        pieces.push('Application activity · ' + (series?.label || value));
        continue;
      }
      const field = fields.namedItem(key);
      if (!field) continue;
      const caption = field.dataset.label || field.labels?.[0]?.firstChild?.textContent.trim() || key;
      const formatted = field.tagName === 'SELECT' ? field.selectedOptions[0]?.textContent : value;
      pieces.push(caption + ' · ' + formatted);
    }
    ui.activeFilters.textContent = pieces.join('  /  ');
  }

  function changeQuery({resetPage=true, keep=false} = {}) {
    invalidate();
    closeDetail();
    if (resetPage) state.page = 1;
    if (!keep) { state.anchor = ''; state.asOf = ''; }
    displayNewRows(0);
    ui.exportStatus.textContent = '';
    if (!keep) {
      state.loaded = false;
      lastChart = null;
      clearPrivateView();
      ui.count.textContent = ui.paging.textContent = '';
      ui.export.disabled = ui.prev.disabled = ui.next.disabled = true;
    }
    loadReport({keep});
  }

  function applyFilters() {
    if (!ui.filters.reportValidity()) return;
    state.filters = selectedFilters();
    describeFilters();
    changeQuery();
  }

  function selectView(view) {
    if (view === state.view) return;
    state.view = view;
    ui.tableHead.replaceChildren();
    ui.tableBody.replaceChildren();
    ui.empty.hidden = true;
    ui.count.textContent = ui.paging.textContent = '';
    for (const tab of ui.viewTabs.querySelectorAll('[data-view]')) {
      tab.setAttribute('aria-selected',String(tab.dataset.view === view));
      tab.tabIndex = tab.dataset.view === view ? 0 : -1;
      if (tab.tabIndex === 0) document.getElementById(tab.getAttribute('aria-controls')).setAttribute('aria-labelledby', tab.id);
    }
    for (const option of ui.sort.querySelectorAll('[data-sort-view]')) {
      option.disabled = option.hidden = option.dataset.sortView !== view;
    }
    if (!ui.sort.selectedOptions[0] || ui.sort.selectedOptions[0].disabled) ui.sort.value = 'received';
    state.sort = ui.sort.value;
    changeQuery({keep:state.anchor !== ''});
  }

  function pauseLabel() {
    ui.pause.disabled = !state.live;
    ui.pause.textContent = state.paused ? 'Resume' : 'Pause';
    ui.pause.setAttribute('aria-pressed',String(state.paused));
    ui.status.textContent = state.paused ? 'Paused' : !state.live ? 'Manual refresh' : historical() ? 'Historical view' : 'Current';
    schedulePoll();
  }

  ui.filters.addEventListener('submit',ev => {ev.preventDefault();applyFilters();});
  fields.namedItem('dateRange').addEventListener('change',syncDates);
  ui.clearFilters.addEventListener('click',() => {
    ui.filters.reset();
    syncDates();
    applyFilters();
  });
  ui.quick?.addEventListener('change',applyFilters);
  ui.chartMode.addEventListener('change',() => {
    state.chartMode = ui.chartMode.value;
    if (lastChart) renderChart(lastChart);
  });
  ui.timezone.addEventListener('change',() => {state.timezone=ui.timezone.value; changeQuery();});
  ui.viewTabs.addEventListener('click',ev => {
    const tab=ev.target.closest('[data-view]'); if (tab) selectView(tab.dataset.view);
  });
  ui.viewTabs.addEventListener('keydown',ev => {
    if (!['ArrowLeft','ArrowRight','Home','End'].includes(ev.key)) return;
    ev.preventDefault();
    const tabs = [...ui.viewTabs.querySelectorAll('[data-view]')];
    const other = ev.key === 'Home' ? tabs[0] : ev.key === 'End' ? tabs[tabs.length-1] : tabs.find(t => t.dataset.view !== state.view);
    if (other) { selectView(other.dataset.view); other.focus(); }
  });
  function updateSort() {state.sort=ui.sort.value; state.direction=ui.direction.value; changeQuery({keep:!!state.anchor});}
  ui.sort.addEventListener('change',updateSort);
  ui.direction.addEventListener('change',updateSort);
  ui.pageSize.addEventListener('change',() => {state.pageSize=Number(ui.pageSize.value);changeQuery({keep:!!state.anchor});});
  function movePage(page) {
    if (page < 1 || page > state.totalPages) return;
    invalidate();
    closeDetail();
    state.page = page;
    ui.prev.disabled = ui.next.disabled = true;
    loadReport({keep:true,listOnly:true});
  }
  ui.prev.addEventListener('click',() => movePage(state.page-1));
  ui.next.addEventListener('click',() => movePage(state.page+1));
  ui.newRows.addEventListener('click',() => changeQuery());
  ui.closeDrawer.addEventListener('click',closeDetail);
  ui.drawer.addEventListener('close',() => {state.detail=null;state.detailResult=null;detailSerial++;});
  ui.refresh.addEventListener('click',() => loadReport({keep:state.page > 1 || !!state.detail}));
  ui.live.addEventListener('change',() => {state.live=ui.live.checked;state.paused=false;pauseLabel();});
  ui.pause.addEventListener('click',() => {state.paused=!state.paused;pauseLabel();});
  ui.interval.addEventListener('change',() => {state.interval=Number(ui.interval.value);schedulePoll();});

  root.addEventListener('click',ev => {
    const sort = ev.target.closest('button[data-sort]');
    if (sort) {
      ui.direction.value = state.sort === sort.dataset.sort && state.direction === 'desc' ? 'asc' : 'desc';
      ui.sort.value=sort.dataset.sort; updateSort(); return;
    }
    const category = ev.target.closest('button[data-category]');
    if (category) {fields.namedItem('category').value=category.dataset.category;applyFilters();return;}
    const filter = ev.target.closest('button[data-filter]');
    if (filter && fields.namedItem(filter.dataset.filter)) {
      fields.namedItem(filter.dataset.filter).value = filter.dataset.value;
      applyFilters();return;
    }
    const record = ev.target.closest('button[data-request],button[data-parent-request]');
    if (record) readDetail({request:record.dataset.parentRequest || record.dataset.request,item:record.dataset.item || ''});
  });

  ui.filters.addEventListener('focusin',ev => {
    const field=ev.target.dataset.optionField;
    if (!field || optionsLoaded.has(field) || !ev.target.list || !state.loaded) return;
    const list = ev.target.list;
    optionsLoaded.add(field);
    run(async (signal,valid) => {
      const data=await get('options',{keep:true,extra:{optionField:field}},signal);
      if (!valid()) return;
      const choices=data.OPTIONS.OPTIONS[field.toUpperCase()] || [];
      list.replaceChildren(...choices.map(choice => {
        const option=document.createElement('option');
        option.value=String(choice.VALUE); option.label=String(choice.LABEL ?? choice.VALUE);return option;
      }));
    }, {failed:() => {optionsLoaded.delete(field);notice('Suggestions are unavailable. You can still enter a filter value.');}});
  });

  ui.export.addEventListener('click',() => {
    if (!state.loaded || ui.export.disabled) return;
    ui.export.disabled=true;
    ui.exportStatus.textContent='Preparing export…';
    run(async (signal, valid) => {
      const blob=await get('export',{keep:true},signal);
      if (!valid()) return;
      const href=URL.createObjectURL(blob);
      const link=document.createElement('a');
      link.href=href;link.download=state.view==='gpsPositions' ? 'fpw-gps-positions.csv' : 'fpw-all-messages.csv';
      root.append(link);link.click();link.remove();
      setTimeout(() => URL.revokeObjectURL(href), 1000);
      ui.exportStatus.textContent='Export downloaded.';
    }, {failed:err => {ui.exportStatus.textContent=err.code==='EXPORT_LIMIT' ?
      'More than 5,000 records match. Narrow the filters to export.' : 'Export unavailable. Try again.';}})
      .finally(() => {ui.export.disabled=!state.loaded || state.authLost;});
  });
  document.addEventListener('visibilitychange',schedulePoll);
  window.addEventListener('pagehide',() => {ended=true;clearTimeout(timer);invalidate();});
  window.addEventListener('pageshow',ev => {if (ev.persisted) location.reload();});
  syncDates();
  for (const option of ui.sort.querySelectorAll('[data-sort-view]')) {
    option.disabled = option.hidden = option.dataset.sortView !== state.view;
  }
  state.filters=selectedFilters();
  describeFilters();
  ui.export.disabled=ui.prev.disabled=ui.next.disabled=true;
  loadReport();
})();
