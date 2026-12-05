<cfcomponent output="false">

  <cfset variables.configPath = "">
  <cfset variables.requiredKeys = [
    "FPW_ENV",
    "FPW_STRIPE_SECRET_KEY",
    "FPW_STRIPE_WEBHOOK_SECRET",
    "FPW_STRIPE_PRICE_PREMIUM_MONTHLY",
    "FPW_STRIPE_PRICE_PREMIUM_YEARLY",
    "FPW_STRIPE_SUCCESS_URL",
    "FPW_STRIPE_CANCEL_URL",
    "FPW_STRIPE_PORTAL_RETURN_URL",
    "FPW_MONITOR_TOKEN"
  ]>

  <cffunction name="init" access="public" returntype="any" output="false">
    <cfargument name="configPath" type="string" required="false" default="">
    <cfscript>
      if (len(trim(arguments.configPath))) {
        variables.configPath = trim(arguments.configPath);
      } else if (isDefined("application") AND structKeyExists(application, "stripeConfigPath") AND len(trim(toString(application.stripeConfigPath)))) {
        variables.configPath = trim(toString(application.stripeConfigPath));
      } else {
        variables.configPath = expandPath("/_fpw_private/stripe-config.json");
      }
      return this;
    </cfscript>
  </cffunction>

  <cffunction name="getSecretKey" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_SECRET_KEY");
    </cfscript>
  </cffunction>

  <cffunction name="getWebhookSecret" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_WEBHOOK_SECRET");
    </cfscript>
  </cffunction>

  <cffunction name="getPremiumMonthlyPriceId" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_PRICE_PREMIUM_MONTHLY");
    </cfscript>
  </cffunction>

  <cffunction name="getPremiumYearlyPriceId" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_PRICE_PREMIUM_YEARLY");
    </cfscript>
  </cffunction>

  <cffunction name="getThreeDayPassPriceId" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_PRICE_THREE_DAY_PASS");
    </cfscript>
  </cffunction>

  <cffunction name="getOneTripPriceId" access="public" returntype="string" output="false">
    <cfscript>
      return getOptionalValue("FPW_STRIPE_PRICE_ONE_TRIP");
    </cfscript>
  </cffunction>

  <cffunction name="getOneTripDisplayAmount" access="public" returntype="string" output="false">
    <cfscript>
      return getOptionalValue("FPW_STRIPE_ONE_TRIP_DISPLAY_AMOUNT");
    </cfscript>
  </cffunction>

  <cffunction name="getPremiumSendCreditModelEnabled" access="public" returntype="boolean" output="false">
    <cfscript>
      var value = lCase(getOptionalValue("FPW_PREMIUM_SEND_CREDIT_MODEL_ENABLED"));
      return listFindNoCase("1,true,yes,on", value) GT 0;
    </cfscript>
  </cffunction>

  <cffunction name="getCheckoutSuccessUrl" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_SUCCESS_URL");
    </cfscript>
  </cffunction>

  <cffunction name="getCheckoutCancelUrl" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_CANCEL_URL");
    </cfscript>
  </cffunction>

  <cffunction name="getBillingPortalReturnUrl" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_STRIPE_PORTAL_RETURN_URL");
    </cfscript>
  </cffunction>

  <cffunction name="getFpwEnv" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_ENV");
    </cfscript>
  </cffunction>

  <cffunction name="getMonitorToken" access="public" returntype="string" output="false">
    <cfscript>
      return getRequiredValue("FPW_MONITOR_TOKEN");
    </cfscript>
  </cffunction>

  <cffunction name="getProductEventsForceFailure" access="public" returntype="string" output="false">
    <cfscript>
      return getOptionalValue("FPW_PRODUCT_EVENTS_FORCE_FAILURE");
    </cfscript>
  </cffunction>

  <cffunction name="isTrackingAuditEnabled" access="public" returntype="boolean" output="false">
    <cfscript>
      var key = "FPW_TRACKING_AUDIT_ENABLED";
      // Local validation can switch recording between requests.
      if (structKeyExists(application, "env") AND listFindNoCase("dev,development,local", application.env)
          AND structKeyExists(application, "trackingTransmissionAuditEnabled")) {
        return isBoolean(application.trackingTransmissionAuditEnabled) AND application.trackingTransmissionAuditEnabled;
      }
      if (structKeyExists(application, "settings") AND isStruct(application.settings)
          AND structKeyExists(application.settings, key)) {
        return application.settings[key];
      }
      var flag = createObject("java", "java.lang.System").getenv(key);
      return !isNull(flag) AND compareNoCase(trim(flag), "true") EQ 0;
    </cfscript>
  </cffunction>

  <cffunction name="getApplicationSettings" access="public" returntype="struct" output="false">
    <cfscript>
      var flagKey = "";
      var config = loadConfig().config;
      var settings = {
        "monitorToken" = getMonitorToken(),
        "env" = getFpwEnv(),
        "FPW_ENV" = getFpwEnv(),
        "FPW_MONITOR_TOKEN" = getMonitorToken(),
        "FPW_PRODUCT_EVENTS_FORCE_FAILURE" = getProductEventsForceFailure(),
        "FPW_STRIPE_SECRET_KEY" = getSecretKey(),
        "FPW_STRIPE_WEBHOOK_SECRET" = getWebhookSecret(),
        "FPW_STRIPE_PRICE_PREMIUM_MONTHLY" = getPremiumMonthlyPriceId(),
        "FPW_STRIPE_PRICE_PREMIUM_YEARLY" = getPremiumYearlyPriceId(),
        "FPW_STRIPE_PRICE_THREE_DAY_PASS" = getThreeDayPassPriceId(),
        "FPW_STRIPE_PRICE_ONE_TRIP" = getOneTripPriceId(),
        "FPW_STRIPE_ONE_TRIP_DISPLAY_AMOUNT" = getOneTripDisplayAmount(),
        "FPW_PREMIUM_SEND_CREDIT_MODEL_ENABLED" = getPremiumSendCreditModelEnabled(),
        "FPW_STRIPE_SUCCESS_URL" = getCheckoutSuccessUrl(),
        "FPW_STRIPE_CANCEL_URL" = getCheckoutCancelUrl(),
        "FPW_STRIPE_PORTAL_RETURN_URL" = getBillingPortalReturnUrl(),
        "FPW_STRIPE_CHECKOUT_SUCCESS_URL" = getCheckoutSuccessUrl(),
        "FPW_STRIPE_CHECKOUT_CANCEL_URL" = getCheckoutCancelUrl(),
        "FPW_STRIPE_BILLING_PORTAL_RETURN_URL" = getBillingPortalReturnUrl()
      };
      for (flagKey in ["FPW_TRACKING_AUDIT_ENABLED", "FPW_FOLLOW_GPS_PUBLICATION_ENABLED"]) {
        if (structKeyExists(config, flagKey)) {
          settings[flagKey] = !isNull(config[flagKey]) AND isSimpleValue(config[flagKey])
            AND (compare(serializeJSON(config[flagKey]), "true") EQ 0
              OR compareNoCase(trim(toString(config[flagKey])), "true") EQ 0);
        }
      }
      return settings;
    </cfscript>
  </cffunction>

  <cffunction name="getConfigStatus" access="public" returntype="struct" output="false">
    <cfscript>
      var loadResult = loadConfig();
      var response = {
        "SUCCESS" = loadResult.SUCCESS,
        "success" = loadResult.SUCCESS,
        "hasSecretKey" = false,
        "hasWebhookSecret" = false,
        "hasPremiumMonthlyPriceId" = false,
        "hasPremiumYearlyPriceId" = false,
        "hasThreeDayPassPriceId" = false,
        "hasOneTripPriceId" = false,
        "hasOneTripDisplayAmount" = false,
        "premiumSendCreditModelEnabled" = false,
        "oneTripCheckoutAvailable" = false,
        "hasCheckoutSuccessUrl" = false,
        "hasCheckoutCancelUrl" = false,
        "hasBillingPortalReturnUrl" = false,
        "configSource" = "json"
      };

      if (!loadResult.SUCCESS) {
        response["ERROR"] = loadResult.ERROR;
        response["errorCode"] = loadResult.ERROR;
        response["MESSAGE"] = loadResult.MESSAGE;
        response["message"] = loadResult.MESSAGE;
        return response;
      }

      response["hasSecretKey"] = len(readValue(loadResult.config, "FPW_STRIPE_SECRET_KEY")) GT 0;
      response["hasWebhookSecret"] = len(readValue(loadResult.config, "FPW_STRIPE_WEBHOOK_SECRET")) GT 0;
      response["hasPremiumMonthlyPriceId"] = len(readValue(loadResult.config, "FPW_STRIPE_PRICE_PREMIUM_MONTHLY")) GT 0;
      response["hasPremiumYearlyPriceId"] = len(readValue(loadResult.config, "FPW_STRIPE_PRICE_PREMIUM_YEARLY")) GT 0;
      response["hasThreeDayPassPriceId"] = len(readValue(loadResult.config, "FPW_STRIPE_PRICE_THREE_DAY_PASS")) GT 0;
      response["hasOneTripPriceId"] = len(readValue(loadResult.config, "FPW_STRIPE_PRICE_ONE_TRIP")) GT 0;
      response["hasOneTripDisplayAmount"] = len(readValue(loadResult.config, "FPW_STRIPE_ONE_TRIP_DISPLAY_AMOUNT")) GT 0;
      response["premiumSendCreditModelEnabled"] = listFindNoCase("1,true,yes,on", lCase(readValue(loadResult.config, "FPW_PREMIUM_SEND_CREDIT_MODEL_ENABLED"))) GT 0;
      response["oneTripCheckoutAvailable"] = response["premiumSendCreditModelEnabled"] AND response["hasOneTripPriceId"] AND response["hasOneTripDisplayAmount"];
      response["hasCheckoutSuccessUrl"] = len(readValue(loadResult.config, "FPW_STRIPE_SUCCESS_URL")) GT 0;
      response["hasCheckoutCancelUrl"] = len(readValue(loadResult.config, "FPW_STRIPE_CANCEL_URL")) GT 0;
      response["hasBillingPortalReturnUrl"] = len(readValue(loadResult.config, "FPW_STRIPE_PORTAL_RETURN_URL")) GT 0;
      return response;
    </cfscript>
  </cffunction>

  <cffunction name="getRequiredValue" access="private" returntype="string" output="false">
    <cfargument name="name" type="string" required="true">
    <cfscript>
      var loadResult = loadConfig();
      if (!loadResult.SUCCESS) {
        return "";
      }
      return readValue(loadResult.config, arguments.name);
    </cfscript>
  </cffunction>

  <cffunction name="getOptionalValue" access="private" returntype="string" output="false">
    <cfargument name="name" type="string" required="true">
    <cfscript>
      var loadResult = loadConfig();
      if (!loadResult.SUCCESS) {
        return "";
      }
      return readValue(loadResult.config, arguments.name);
    </cfscript>
  </cffunction>

  <cffunction name="loadConfig" access="private" returntype="struct" output="false">
    <cfscript>
      var rawContent = "";
      var parsedConfig = {};
      var key = "";

      if (!fileExists(variables.configPath)) {
        return buildConfigError("STRIPE_CONFIG_FILE_MISSING", "Stripe JSON configuration is missing.");
      }

      try {
        rawContent = fileRead(variables.configPath, "utf-8");
      } catch (any readErr) {
        return buildConfigError("STRIPE_CONFIG_FILE_UNREADABLE", "Stripe JSON configuration could not be read.");
      }

      try {
        parsedConfig = deserializeJSON(rawContent, false);
      } catch (any parseErr) {
        return buildConfigError("STRIPE_CONFIG_JSON_INVALID", "Stripe JSON configuration is invalid.");
      }

      if (!isStruct(parsedConfig)) {
        return buildConfigError("STRIPE_CONFIG_JSON_INVALID", "Stripe JSON configuration is invalid.");
      }

      for (key in variables.requiredKeys) {
        if (!structKeyExists(parsedConfig, key)) {
          return buildConfigError("STRIPE_CONFIG_KEY_MISSING", "Stripe JSON configuration is incomplete.");
        }
        if (!len(readValue(parsedConfig, key))) {
          return buildConfigError("STRIPE_CONFIG_KEY_BLANK", "Stripe JSON configuration is incomplete.");
        }
      }

      return {
        "SUCCESS" = true,
        "success" = true,
        "config" = parsedConfig
      };
    </cfscript>
  </cffunction>

  <cffunction name="readValue" access="private" returntype="string" output="false">
    <cfargument name="source" type="struct" required="true">
    <cfargument name="name" type="string" required="true">
    <cfscript>
      if (structKeyExists(arguments.source, arguments.name) AND !isNull(arguments.source[arguments.name])) {
        return trim(toString(arguments.source[arguments.name]));
      }
      return "";
    </cfscript>
  </cffunction>

  <cffunction name="buildConfigError" access="private" returntype="struct" output="false">
    <cfargument name="errorCode" type="string" required="true">
    <cfargument name="message" type="string" required="true">
    <cfscript>
      return {
        "SUCCESS" = false,
        "success" = false,
        "ERROR" = arguments.errorCode,
        "errorCode" = arguments.errorCode,
        "MESSAGE" = arguments.message,
        "message" = arguments.message,
        "config" = {}
      };
    </cfscript>
  </cffunction>

</cfcomponent>
