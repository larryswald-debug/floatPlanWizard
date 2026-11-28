<cfsetting showdebugoutput="false">
<cfscript>
  tokenValue = "";
  optOutResult = { success = false };
  isSuccess = false;
  remoteAddress = structKeyExists(cgi, "remote_addr") ? cgi.remote_addr : "";
  userAgent = structKeyExists(cgi, "http_user_agent") ? cgi.http_user_agent : "";

  if (structKeyExists(url, "t")) {
    tokenValue = trim(toString(url.t));
  }

  if (len(tokenValue)) {
    try {
      optOutResult = createObject("component", "fpw.api.v1.EmailOptOutService").init().processOptOutToken(
        token = tokenValue,
        source = "unsubscribe_page",
        ipAddress = remoteAddress,
        userAgent = userAgent
      );
      isSuccess = optOutResult.success;
    } catch (any err) {
      isSuccess = false;
      cflog(
        file = "fpw_email",
        type = "warning",
        text = "unsubscribe.cfm OPTOUT_PROCESS_FAILED | time=#now()#"
      );
    }
  }
</cfscript>
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Email Preferences | FloatPlanWizard.com</title>
  <style>
    body {
      margin: 0;
      background: #f5f7fa;
      color: #212529;
      font-family: Arial, Helvetica, sans-serif;
      line-height: 1.5;
    }
    .page {
      max-width: 720px;
      margin: 0 auto;
      padding: 48px 16px;
    }
    .panel {
      background: #fff;
      border: 1px solid #dee2e6;
      border-radius: 8px;
      padding: 28px;
    }
    .brand {
      color: #0b2f4f;
      font-size: 22px;
      font-weight: 700;
      margin: 0 0 18px;
    }
    h1 {
      font-size: 24px;
      margin: 0 0 14px;
    }
    p {
      margin: 0 0 14px;
    }
    .muted {
      color: #495057;
      font-size: 14px;
    }
  </style>
  <link rel="stylesheet" media="screen" href="assets/css/fpw-public-light.css">
</head>
<body class="fpw-public-light">
  <main class="page">
    <section class="panel" aria-labelledby="email-preferences-title">
      <p class="brand">FloatPlanWizard.com</p>
      <cfif isSuccess>
        <h1 id="email-preferences-title">Email Preference Updated</h1>
        <p>You have been opted out of non-essential FloatPlanWizard.com emails.</p>
        <p class="muted">Some FloatPlanWizard.com emails are required to operate your account or complete actions you request. For example, sending a float plan requires email delivery. To stop all account-related and service-related emails, you must close your FloatPlanWizard.com account.</p>
      <cfelse>
        <h1 id="email-preferences-title">We Could Not Process This Link</h1>
        <p>We could not process this opt-out link. The link may be invalid or expired. Please contact support@floatplanwizard.com for help.</p>
      </cfif>
    </section>
  </main>
</body>
</html>
