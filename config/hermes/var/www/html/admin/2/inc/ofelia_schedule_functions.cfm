<!---
Hermes Secure Email Gateway Copyright Dionyssios Edwards 2011-2026. All Rights Reserved.

This file is part of Hermes Secure Email Gateway Community Edition.

    Hermes Secure Email Gateway Community Edition is free software: you can redistribute it and/or modify
    it under the terms of the GNU Affero General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    Hermes Secure Email Gateway Community Edition is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU Affero General Public License
    along with Hermes Secure Email Gateway Community Edition.  If not, see <https://www.gnu.org/licenses/agpl.html>.
--->
<!---
OFELIA SCHEDULE FUNCTIONS (#343). Shared by view_scheduled_tasks.cfm and
inc/save_ofelia_schedule_action.cfm. Include once per request.

The console edits three schedule shapes, the only ones Hermes ships:
  interval  "@every <n><s|m|h>"      for example @every 15m
  daily     "0 <MM> <HH> * * *"      for example 0 30 02 * * *
  hourly    "0 <MM> * * * *"         for example 0 15 * * * *
A stored schedule of any other form was set outside the console and is shown
read-only. The save action builds the string from validated fields; it never
takes a schedule string from the browser.

Leading space: some seed rows store the cron forms as " 0 30 01 * * *". The
generator writes the value verbatim, so a daily or hourly row keeps its
leading space when it is changed.
--->
<cfscript>
    // Jobs whose schedule another page owns. Value = page and label.
    ofeliaScheduleOwners = {
        "hermes-fangfrisch-refresh": { page: "view_malware_feeds.cfm", label: "Malware Feeds" }
    };

    // Shortest interval allowed per job, in seconds. Default 60.
    // Directory sync enumerates every connection in full (no delta, 30 minute
    // timeout); Nextcloud's background jobs are meant to run every 5 minutes.
    ofeliaScheduleFloors = {
        "hermes-directory-sync": 300,
        "hermes-nextcloud-cron": 300
    };
    ofeliaScheduleDefaultFloor = 60;
    ofeliaScheduleCeiling = 86400;

    function ofeliaJobDisplayName(jobName) {
        return REReplace(jobName, '^\[job-exec\s+"([^"]+)".*$', "\1");
    }

    function ofeliaFloorSeconds(displayName) {
        return StructKeyExists(ofeliaScheduleFloors, displayName)
            ? ofeliaScheduleFloors[displayName] : ofeliaScheduleDefaultFloor;
    }

    // Returns {shape, n, unit, hh, mm, lead}; shape "other" when the value
    // is not one of the three console shapes.
    function parseOfeliaSchedule(raw) {
        var r = { shape: "other", n: "", unit: "", hh: "", mm: "", lead: "" };
        var s = isNull(raw) ? "" : raw;
        if (Left(s, 1) EQ " ") { r.lead = " "; }
        var t = Trim(s);
        var m = REFind("^@every\s+([0-9]{1,6})([smh])$", t, 1, true);
        if (m.pos[1] GT 0) {
            r.shape = "interval";
            r.n = Val(Mid(t, m.pos[2], m.len[2]));
            r.unit = Mid(t, m.pos[3], m.len[3]);
            r.lead = "";
            return r;
        }
        var f = ListToArray(REReplace(t, "\s+", " ", "ALL"), " ");
        if (ArrayLen(f) EQ 6 AND f[1] EQ "0" AND f[4] EQ "*" AND f[5] EQ "*" AND f[6] EQ "*"
            AND REFind("^[0-9]{1,2}$", f[2]) AND Val(f[2]) LTE 59) {
            if (f[3] EQ "*") {
                r.shape = "hourly";
                r.mm = Val(f[2]);
                return r;
            }
            if (REFind("^[0-9]{1,2}$", f[3]) AND Val(f[3]) LTE 23) {
                r.shape = "daily";
                r.mm = Val(f[2]);
                r.hh = Val(f[3]);
                return r;
            }
        }
        r.lead = "";
        return r;
    }

    function ofeliaUnitSeconds(unit) {
        switch (unit) {
            case "s": return 1;
            case "m": return 60;
            case "h": return 3600;
        }
        return 0;
    }

    function ofeliaSecondsText(sec) {
        if (sec MOD 3600 EQ 0) return (sec / 3600) & ((sec EQ 3600) ? " hour" : " hours");
        if (sec MOD 60 EQ 0) return (sec / 60) & ((sec EQ 60) ? " minute" : " minutes");
        return sec & " seconds";
    }

    // Builds a schedule from form fields. Returns {ok, schedule, error}.
    // lead: the leading space to keep for the cron shapes ("" or " ").
    function buildOfeliaSchedule(shape, n, unit, hh, mm, lead, floorSec) {
        var accepted = "Choose Every (a number of seconds, minutes or hours), Daily at (a time) or Hourly at (a minute).";
        if (shape EQ "interval") {
            if (NOT REFind("^[0-9]{1,6}$", n) OR NOT ListFind("s,m,h", unit)) {
                return { ok: false, schedule: "", error: "Enter a whole number and choose seconds, minutes or hours. " & accepted };
            }
            var sec = Val(n) * ofeliaUnitSeconds(unit);
            if (sec LT floorSec) {
                return { ok: false, schedule: "", error: "This task can run at most every " & ofeliaSecondsText(floorSec) & "." };
            }
            if (sec GT ofeliaScheduleCeiling) {
                return { ok: false, schedule: "", error: "An interval can be at most 24 hours. Use Daily at for a daily run." };
            }
            return { ok: true, schedule: "@every " & Val(n) & unit, error: "" };
        }
        if (shape EQ "daily" OR shape EQ "hourly") {
            if (NOT REFind("^[0-9]{1,2}$", mm) OR Val(mm) GT 59) {
                return { ok: false, schedule: "", error: "Enter a minute from 0 to 59. " & accepted };
            }
            if (shape EQ "hourly") {
                if (3600 LT floorSec) {
                    return { ok: false, schedule: "", error: "This task can run at most every " & ofeliaSecondsText(floorSec) & "." };
                }
                return { ok: true, schedule: lead & "0 " & NumberFormat(Val(mm), "00") & " * * * *", error: "" };
            }
            if (NOT REFind("^[0-9]{1,2}$", hh) OR Val(hh) GT 23) {
                return { ok: false, schedule: "", error: "Enter an hour from 0 to 23. " & accepted };
            }
            return { ok: true, schedule: lead & "0 " & NumberFormat(Val(mm), "00") & " " & NumberFormat(Val(hh), "00") & " * * *", error: "" };
        }
        return { ok: false, schedule: "", error: accepted };
    }

    // Human-readable form of a stored schedule. Anything not understood is
    // returned as stored.
    function humanizeOfeliaSchedule(rawSched) {
        var s = isNull(rawSched) ? "" : Trim(rawSched);
        if (s EQ "") return "-";

        if (REFindNoCase("^@every\s+", s)) {
            var dur = Trim(ReplaceNoCase(s, "@every", "", "one"));
            var m = REFind("^(\d+)([smhd])$", dur, 1, true);
            if (m.pos[1] GT 0) {
                var n = Val(Mid(dur, m.pos[2], m.len[2]));
                var unit = Mid(dur, m.pos[3], m.len[3]);
                var unitName = "";
                switch (unit) {
                    case "s": unitName = (n EQ 1) ? "second" : "seconds"; break;
                    case "m": unitName = (n EQ 1) ? "minute" : "minutes"; break;
                    case "h": unitName = (n EQ 1) ? "hour"   : "hours";   break;
                    case "d": unitName = (n EQ 1) ? "day"    : "days";    break;
                }
                if (n EQ 1) return "Every " & unitName;
                return "Every " & n & " " & unitName;
            }
            return "Every " & dur;
        }

        // 6-field cron: sec min hr dom mon dow
        var fields = ListToArray(REReplace(s, "\s+", " ", "ALL"), " ");
        if (ArrayLen(fields) EQ 6) {
            var secF = fields[1]; var minF = fields[2]; var hrF = fields[3];
            var domF = fields[4]; var monF = fields[5]; var dowF = fields[6];
            var allStars = (domF EQ "*" AND monF EQ "*");
            var numericTime = (IsNumeric(secF) AND IsNumeric(minF) AND IsNumeric(hrF));

            if (allStars AND dowF EQ "*" AND hrF EQ "*" AND IsNumeric(secF) AND IsNumeric(minF)) {
                return "Hourly at minute " & NumberFormat(Val(minF), "00");
            }
            if (allStars AND dowF EQ "*" AND numericTime) {
                return "Daily at " & NumberFormat(Val(hrF), "00") & ":" & NumberFormat(Val(minF), "00");
            }
            if (allStars AND dowF NEQ "*" AND numericTime) {
                var dowNames = { "0": "Sunday", "1": "Monday", "2": "Tuesday", "3": "Wednesday",
                                 "4": "Thursday", "5": "Friday", "6": "Saturday" };
                if (StructKeyExists(dowNames, dowF)) {
                    return dowNames[dowF] & "s at " & NumberFormat(Val(hrF), "00") & ":" & NumberFormat(Val(minF), "00");
                }
            }
            if (domF NEQ "*" AND monF EQ "*" AND dowF EQ "*" AND IsNumeric(domF) AND numericTime) {
                return "Monthly on day " & domF & " at " & NumberFormat(Val(hrF), "00") & ":" & NumberFormat(Val(minF), "00");
            }
        }

        // 5-field cron (no seconds): min hr dom mon dow
        if (ArrayLen(fields) EQ 5) {
            if (fields[3] EQ "*" AND fields[4] EQ "*" AND fields[5] EQ "*"
                AND IsNumeric(fields[1]) AND IsNumeric(fields[2])) {
                return "Daily at " & NumberFormat(Val(fields[2]), "00") & ":" & NumberFormat(Val(fields[1]), "00");
            }
        }
        return s;
    }
</cfscript>
