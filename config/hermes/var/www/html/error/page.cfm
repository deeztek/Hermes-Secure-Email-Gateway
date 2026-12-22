<!---
Hermes SEG error page body (#317). Shared by missing.cfm and general.cfm.
Expects variables.errCode, variables.errTitle and variables.errText (all set
in code, never from the request). Self-contained: inline CSS and absolute
/dist/ paths, so it renders the same whatever URL raised the error.
--->
<cfcontent reset="true" type="text/html; charset=utf-8"><!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="robots" content="noindex, nofollow">
    <title>Hermes SEG | <cfoutput>#EncodeForHTML(variables.errTitle)#</cfoutput></title>
    <link rel="icon" href="/dist/img/favicon.ico">
    <style>
        :root { --orange: #f7941e; --orange-dark: #e07d05; --ink: #2d3748; --muted: #718096; --line: #e2e8f0; }
        * { box-sizing: border-box; }
        html, body { height: 100%; margin: 0; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
            background: linear-gradient(135deg, #f5f7fa 0%, #e9eef3 100%);
            color: var(--ink);
            display: flex; align-items: center; justify-content: center;
            padding: 24px;
        }
        .wrap { width: 100%; max-width: 460px; text-align: center; }
        .logo { width: 168px; max-width: 60%; height: auto; margin-bottom: 20px; }
        .card {
            background: #fff; border-radius: 18px; padding: 36px 32px;
            border: 1px solid var(--line);
            box-shadow: 0 10px 40px rgba(45, 55, 72, 0.12);
        }
        .code { font-size: 3rem; font-weight: 700; color: var(--orange); margin: 0; line-height: 1; }
        h1 { font-size: 1.4rem; font-weight: 700; margin: 12px 0 8px; }
        p { color: var(--muted); margin: 0 0 24px; font-size: 0.95rem; line-height: 1.5; }
        a.cta {
            display: inline-block; background: var(--orange); color: #fff; text-decoration: none;
            font-weight: 600; font-size: 1rem; padding: 12px 28px; border-radius: 10px;
            box-shadow: 0 4px 14px rgba(247, 148, 30, 0.4);
        }
        a.cta:hover { background: var(--orange-dark); }
        footer { margin-top: 30px; font-size: 0.78rem; color: var(--muted); }
    </style>
</head>
<body>
    <main class="wrap">
        <img class="logo" src="/dist/img/hermes_logo_new_orange2.png" alt="Hermes Secure Email Gateway">
        <div class="card">
            <cfoutput>
            <p class="code">#EncodeForHTML(variables.errCode)#</p>
            <h1>#EncodeForHTML(variables.errTitle)#</h1>
            <p>#EncodeForHTML(variables.errText)#</p>
            </cfoutput>
            <a class="cta" href="/">Go to the home page</a>
        </div>
        <footer>Hermes Secure Email Gateway</footer>
    </main>
</body>
</html>
