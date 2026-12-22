<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards. All Rights Reserved.

This file is part of Hermes Secure Email Gateway Pro Edition.

Hermes Secure Email Gateway Pro Edition is NOT free software. It is covered under the Hermes Secure Email Gateway Pro Edition License.

You should have received a copy of the Hermes Secure Email Gateway Pro Edition License along with Hermes Secure Email Gateway Pro Edition Software.  If not, see https://docs.deeztek.com/books/hermes-seg-general-documentation/page/hermes-secure-email-gateway-pro-end-user-license-agreement-eula.
--->

<!--- Dashboard Pro activity cards (#430 Link Guard; #431 Intrusion Prevention).

     Included by index.cfm under Messages Processed. On Community one line
     replaces the cards: no placeholder or greyed-out chart. The data
     endpoints (api/get_linkguard_stats.cfm) check the edition themselves. --->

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

</cfif>
