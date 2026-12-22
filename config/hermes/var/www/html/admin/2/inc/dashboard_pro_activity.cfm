<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.

This file is part of Hermes Secure Email Gateway Pro Edition.

Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.

You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
--->

<!--- Dashboard Pro activity cards (#430 Link Guard; #431 Intrusion Prevention).

     Included by index.cfm under Messages Processed. On Community one line
     replaces the cards: no placeholder or greyed-out chart. The data
     endpoints (api/get_linkguard_stats.cfm, api/get_ips_stats.cfm) check
     the edition themselves. --->

<cfif NOT isDefined("session.edition") OR session.edition NEQ "Pro">

<p class="text-muted mb-4">
  <i class="fas fa-info-circle"></i>
  Link Guard and Intrusion Prevention activity charts are available in Pro.
  <a href="view_system_settings.cfm">Enter a serial number</a>
</p>

<cfelse>

<!-- Link Guard Activity Card -->
<div class="card mb-4">
  <div class="card-header d-flex justify-content-between align-items-center">
    <h3 class="card-title">
      <i class="fas fa-link"></i>
      Link Guard Activity
    </h3>
    <div class="card-tools">
      <select id="lgPeriodSelect" class="form-select form-select-sm" style="width: auto;">
        <option value="0.25">Past 15 Minutes</option>
        <option value="1">Past Hour</option>
        <option value="8">Past 8 Hours</option>
        <option value="12">Past 12 Hours</option>
        <option value="24" selected>Past 24 Hours</option>
        <option value="168">Past 7 Days</option>
        <option value="336">Past 14 Days</option>
        <option value="504">Past 21 Days</option>
        <option value="720">Past 30 Days</option>
      </select>
    </div>
  </div>

  <div class="card-body">
    <div id="lgUnavailable" class="text-muted" style="display: none;">
      <i class="fas fa-exclamation-triangle"></i>
      <span id="lgUnavailableText">Link Guard is not reachable, so its activity cannot be shown.</span>
    </div>
    <div id="lgStatsBody" class="row">
      <div class="col-md-8">
        <div class="chart-container" style="position: relative; height: 250px;">
          <canvas id="lgStatsChart"></canvas>
        </div>
      </div>
      <div class="col-md-4">
        <div class="d-flex flex-column justify-content-center h-100">
          <h4 class="text-center mb-3">Clicks: <span id="lg-total" class="fw-bold">0</span></h4>
          <table class="table table-sm table-borderless">
            <tbody>
              <tr>
                <td><span class="badge" style="background-color: #28a745;">&nbsp;&nbsp;</span> Clean</td>
                <td class="text-end fw-bold" id="lg-clean">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #ffc107;">&nbsp;&nbsp;</span> Suspicious</td>
                <td class="text-end fw-bold" id="lg-suspicious">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #dc3545;">&nbsp;&nbsp;</span> Malicious</td>
                <td class="text-end fw-bold" id="lg-malicious">0</td>
              </tr>
              <tr>
                <td><span class="badge" style="background-color: #6c757d;">&nbsp;&nbsp;</span> Invalid / expired</td>
                <td class="text-end fw-bold" id="lg-invalid">0</td>
              </tr>
              <tr><td colspan="2"><hr class="my-1"></td></tr>
              <tr>
                <td>Blocked</td>
                <td class="text-end fw-bold" id="lg-blocked">0</td>
              </tr>
              <tr>
                <td>Warned</td>
                <td class="text-end fw-bold" id="lg-warned">0</td>
              </tr>
              <tr>
                <td>Proceeded after a warning</td>
                <td class="text-end fw-bold" id="lg-proceeded">0</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  </div>
</div>

<script>
(function() {
  var lgChart = null;
  var lgPeriod = '24';
  var lgSeriesDefs = [
    { key: 'clean',      label: 'Clean',             color: '#28a745', axis: 'yClean' },
    { key: 'suspicious', label: 'Suspicious',        color: '#ffc107', axis: 'y' },
    { key: 'malicious',  label: 'Malicious',         color: '#dc3545', axis: 'y' },
    { key: 'invalid',    label: 'Invalid / expired', color: '#6c757d', axis: 'y' }
  ];

  function lgLabel(unixSeconds, bucketSeconds) {
    var d = new Date(unixSeconds * 1000);
    if (bucketSeconds >= 86400) {
      return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
    }
    if (bucketSeconds >= 21600) {
      return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) + ' ' +
             d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
    }
    return d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
  }

  function lgShow(ok, text) {
    document.getElementById('lgStatsBody').style.display = ok ? '' : 'none';
    document.getElementById('lgUnavailable').style.display = ok ? 'none' : 'block';
    if (!ok && text) document.getElementById('lgUnavailableText').textContent = text;
  }

  function lgRefresh(period) {
    if (period) lgPeriod = period;
    fetch('/admin/2/api/get_linkguard_stats.cfm?period=' + encodeURIComponent(lgPeriod) + '&tz=' + new Date().getTimezoneOffset() + '&_=' + Date.now())
      .then(function(r) { return r.json(); })
      .then(function(raw) {
        // Lucee serializeJSON may upper-case keys; normalise to lower case.
        var data = {};
        Object.keys(raw).forEach(function(k) { data[k.toLowerCase()] = raw[k]; });
        if (data.series) {
          var s = {};
          Object.keys(data.series).forEach(function(k) { s[k.toLowerCase()] = data.series[k]; });
          data.series = s;
        }
        if (!data.success) {
          lgShow(false, data.reason === 'unreachable'
            ? 'Link Guard is not reachable, so its activity cannot be shown.'
            : 'Link Guard activity is temporarily unavailable.');
          return;
        }
        lgShow(true);
        ['total', 'clean', 'suspicious', 'malicious', 'invalid', 'blocked', 'warned', 'proceeded'].forEach(function(k) {
          document.getElementById('lg-' + k).textContent = (data[k] || 0).toLocaleString();
        });
        lgDraw(data);
      })
      .catch(function() {
        lgShow(false, 'Link Guard activity is temporarily unavailable.');
      });
  }

  function lgDraw(data) {
    var canvas = document.getElementById('lgStatsChart');
    if (!canvas || typeof Chart === 'undefined') return;
    var buckets = data.buckets || [];
    var series = data.series || {};
    var bs = data.bucketseconds;
    var chartData = {
      labels: buckets.map(function(t) { return lgLabel(t, bs); }),
      datasets: lgSeriesDefs.map(function(def) {
        return {
          label: def.label,
          data: series[def.key] || [],
          borderColor: def.color,
          backgroundColor: def.color,
          yAxisID: def.axis,
          borderWidth: def.key === 'clean' ? 2.5 : 2,
          pointRadius: buckets.length > 24 ? 0 : 2,
          pointHoverRadius: 4,
          tension: 0.25,
          fill: false
        };
      })
    };
    var chartOptions = {
      responsive: true,
      maintainAspectRatio: false,
      interaction: { mode: 'index', intersect: false },
      plugins: {
        legend: { display: false },
        tooltip: { callbacks: { label: function(c) { return c.dataset.label + ': ' + (c.raw || 0).toLocaleString(); } } }
      },
      scales: {
        x: { ticks: { autoSkip: true, maxTicksLimit: 8, maxRotation: 0 } },
        y: { position: 'left', beginAtZero: true, ticks: { precision: 0 }, title: { display: true, text: 'Suspicious / Malicious / Invalid' } },
        yClean: { position: 'right', beginAtZero: true, ticks: { precision: 0, color: '#28a745' }, title: { display: true, text: 'Clean', color: '#28a745' }, grid: { drawOnChartArea: false } }
      }
    };
    if (lgChart) {
      lgChart.data = chartData;
      lgChart.options = chartOptions;
      lgChart.update();
    } else {
      lgChart = new Chart(canvas.getContext('2d'), { type: 'line', data: chartData, options: chartOptions });
    }
  }

  function lgInit() {
    var sel = document.getElementById('lgPeriodSelect');
    if (sel) sel.addEventListener('change', function() { lgRefresh(this.value); });
    lgRefresh();
    setInterval(function() { lgRefresh(); }, 60000);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', lgInit);
  } else {
    lgInit();
  }
})();
</script>

<!-- Intrusion Prevention Activity Card -->
<div class="card mb-4">
  <div class="card-header d-flex justify-content-between align-items-center">
    <h3 class="card-title">
      <i class="fas fa-shield-alt"></i>
      Intrusion Prevention Activity
    </h3>
    <div class="card-tools">
      <select id="ipsPeriodSelect" class="form-select form-select-sm" style="width: auto;">
        <option value="0.25">Past 15 Minutes</option>
        <option value="1">Past Hour</option>
        <option value="8">Past 8 Hours</option>
        <option value="12">Past 12 Hours</option>
        <option value="24" selected>Past 24 Hours</option>
        <option value="168">Past 7 Days</option>
        <option value="336">Past 14 Days</option>
        <option value="504">Past 21 Days</option>
        <option value="720">Past 30 Days</option>
      </select>
    </div>
  </div>

  <div class="card-body">
    <div id="ipsUnavailable" class="text-muted" style="display: none;">
      <i class="fas fa-exclamation-triangle"></i>
      Intrusion Prevention activity is temporarily unavailable.
    </div>
    <div id="ipsStatsBody" class="row">
      <div class="col-md-8">
        <div class="chart-container" style="position: relative; height: 250px;">
          <canvas id="ipsStatsChart"></canvas>
        </div>
      </div>
      <div class="col-md-4">
        <div class="d-flex flex-column justify-content-center h-100">
          <h4 class="text-center mb-3">Bans: <span id="ips-total" class="fw-bold">0</span></h4>
          <table class="table table-sm table-borderless mb-1">
            <tbody>
              <tr>
                <td>Currently banned</td>
                <td class="text-end fw-bold" id="ips-current">0</td>
              </tr>
              <tr>
                <td>Repeat offenders (3 or more bans)</td>
                <td class="text-end fw-bold" id="ips-repeat">0</td>
              </tr>
            </tbody>
          </table>
          <table class="table table-sm table-borderless mb-1">
            <tbody id="ips-jails"></tbody>
          </table>
          <table class="table table-sm table-borderless">
            <tbody id="ips-repeat-list"></tbody>
          </table>
        </div>
      </div>
    </div>
  </div>
</div>

<script>
(function() {
  var ipsChart = null;
  var ipsPeriod = '24';
  var ipsColors = ['#dc3545', '#fd7e14', '#ffc107', '#20c997', '#0d6efd', '#6f42c1', '#d63384', '#6c757d', '#198754', '#0dcaf0'];
  var ipsColorFor = {};

  function ipsColor(jail) {
    if (!(jail in ipsColorFor)) {
      ipsColorFor[jail] = ipsColors[Object.keys(ipsColorFor).length % ipsColors.length];
    }
    return ipsColorFor[jail];
  }

  function ipsLabel(unixSeconds, bucketSeconds) {
    var d = new Date(unixSeconds * 1000);
    if (bucketSeconds >= 86400) {
      return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
    }
    if (bucketSeconds >= 21600) {
      return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) + ' ' +
             d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
    }
    return d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
  }

  // Lucee serializeJSON may upper-case keys; lower-case them recursively.
  function lower(o) {
    if (Array.isArray(o)) return o.map(lower);
    if (o && typeof o === 'object') {
      var r = {};
      Object.keys(o).forEach(function(k) { r[k.toLowerCase()] = lower(o[k]); });
      return r;
    }
    return o;
  }

  function row(tbody, left, right, swatch) {
    var tr = document.createElement('tr');
    var td1 = document.createElement('td');
    if (swatch) {
      var b = document.createElement('span');
      b.className = 'badge';
      b.style.backgroundColor = swatch;
      b.innerHTML = '&nbsp;&nbsp;';
      td1.appendChild(b);
      td1.appendChild(document.createTextNode(' '));
    }
    td1.appendChild(document.createTextNode(left));
    var td2 = document.createElement('td');
    td2.className = 'text-end fw-bold';
    td2.textContent = right;
    tr.appendChild(td1);
    tr.appendChild(td2);
    tbody.appendChild(tr);
  }

  function heading(tbody, text) {
    var tr = document.createElement('tr');
    var td = document.createElement('td');
    td.colSpan = 2;
    td.className = 'text-muted small pt-2';
    td.textContent = text;
    tr.appendChild(td);
    tbody.appendChild(tr);
  }

  function ipsRefresh(period) {
    if (period) ipsPeriod = period;
    fetch('/admin/2/api/get_ips_stats.cfm?period=' + encodeURIComponent(ipsPeriod) + '&tz=' + new Date().getTimezoneOffset() + '&_=' + Date.now())
      .then(function(r) { return r.json(); })
      .then(function(raw) {
        var data = lower(raw);
        var ok = !!data.success;
        document.getElementById('ipsStatsBody').style.display = ok ? '' : 'none';
        document.getElementById('ipsUnavailable').style.display = ok ? 'none' : 'block';
        if (!ok) return;

        document.getElementById('ips-total').textContent = (data.total || 0).toLocaleString();
        document.getElementById('ips-current').textContent = (data.current || 0).toLocaleString();
        document.getElementById('ips-repeat').textContent = (data.repeatcount || 0).toLocaleString();

        var series = data.series || [];
        var jt = document.getElementById('ips-jails');
        jt.innerHTML = '';
        if ((data.topjails || []).length) heading(jt, 'Top jails');
        (data.topjails || []).forEach(function(t, i) {
          row(jt, t.label, (t.count || 0).toLocaleString(), series[i] ? ipsColor(series[i].jail) : null);
        });

        var rl = document.getElementById('ips-repeat-list');
        rl.innerHTML = '';
        if ((data.repeatoffenders || []).length) heading(rl, 'Most banned addresses');
        (data.repeatoffenders || []).forEach(function(o) {
          row(rl, o.ip, (o.count || 0).toLocaleString() + ' bans');
        });

        ipsDraw(data, series);
      })
      .catch(function() {
        document.getElementById('ipsStatsBody').style.display = 'none';
        document.getElementById('ipsUnavailable').style.display = 'block';
      });
  }

  function ipsDraw(data, series) {
    var canvas = document.getElementById('ipsStatsChart');
    if (!canvas || typeof Chart === 'undefined') return;
    var buckets = data.buckets || [];
    var bs = data.bucketseconds;
    var chartData = {
      labels: buckets.map(function(t) { return ipsLabel(t, bs); }),
      datasets: series.map(function(s) {
        return { label: s.label, data: s.data || [], backgroundColor: ipsColor(s.jail), borderWidth: 0 };
      })
    };
    var chartOptions = {
      responsive: true,
      maintainAspectRatio: false,
      interaction: { mode: 'index', intersect: false },
      plugins: {
        legend: { display: series.length > 0, position: 'bottom', labels: { boxWidth: 12 } },
        tooltip: { callbacks: { label: function(c) { return c.dataset.label + ': ' + (c.raw || 0).toLocaleString(); } } }
      },
      scales: {
        x: { stacked: true, ticks: { autoSkip: true, maxTicksLimit: 8, maxRotation: 0 } },
        y: { stacked: true, beginAtZero: true, ticks: { precision: 0 }, title: { display: true, text: 'Bans' } }
      }
    };
    if (ipsChart) {
      ipsChart.data = chartData;
      ipsChart.options = chartOptions;
      ipsChart.update();
    } else {
      ipsChart = new Chart(canvas.getContext('2d'), { type: 'bar', data: chartData, options: chartOptions });
    }
  }

  function ipsInit() {
    var sel = document.getElementById('ipsPeriodSelect');
    if (sel) sel.addEventListener('change', function() { ipsRefresh(this.value); });
    ipsRefresh();
    setInterval(function() { ipsRefresh(); }, 60000);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', ipsInit);
  } else {
    ipsInit();
  }
})();
</script>

</cfif>
