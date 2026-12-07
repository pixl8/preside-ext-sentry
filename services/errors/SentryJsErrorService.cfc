/**
 * @presideService true
 * @singleton      true
 */
component {

	property name="systemConfigurationService" inject="systemConfigurationService";

	variables.MAX_PAYLOAD_BYTES = 32768;

	public function init() {
		return this;
	}

	public boolean function isConfigured() {
		return Len( Trim( _getApiKey() ) ) > 0;
	}

	public boolean function isJsReportingEnabled( required string surface ) {
		if ( !isConfigured() ) {
			return false;
		}

		var settingName = "";
		switch( arguments.surface ) {
			case "admin":
				settingName = "js_admin_enabled";
				break;
			case "frontend":
				settingName = "js_frontend_enabled";
				break;
			default:
				return false;
		}

		var setting = systemConfigurationService.getSetting( "sentry", settingName, "1" );

		return !IsBoolean( setting ) || setting;
	}

	/**
	 * Parses and validates a browser error payload.
	 * Returns an empty struct when the payload is invalid.
	 */
	public struct function parseAndValidatePayload( required string rawBody ) {
		if ( !Len( Trim( arguments.rawBody ) ) ) {
			return {};
		}
		if ( Len( arguments.rawBody ) > variables.MAX_PAYLOAD_BYTES ) {
			return {};
		}
		if ( !IsJson( arguments.rawBody ) ) {
			return {};
		}

		var parsed = DeserializeJson( arguments.rawBody );
		if ( !IsStruct( parsed ) ) {
			return {};
		}

		var message = Trim( parsed.message ?: "" );
		if ( !Len( message ) || Len( message ) > 2000 ) {
			return {};
		}

		var surface = LCase( Trim( parsed.surface ?: "" ) );
		if ( surface != "admin" && surface != "frontend" ) {
			return {};
		}

		var errorType = _truncate( Trim( parsed.type ?: "Error" ), 200 );
		var payload = {
			  message  = message
			, surface  = surface
			, type     = errorType
			, stack    = _truncate( Trim( parsed.stack ?: "" ), 8000 )
			, filename = _truncate( Trim( parsed.filename ?: "" ), 500 )
			, url      = _truncate( Trim( parsed.url ?: "" ), 2000 )
			, lineno   = Val( parsed.lineno ?: 0 )
			, colno    = Val( parsed.colno ?: 0 )
		};

		if ( errorType == "SecurityPolicyViolation" ) {
			payload.blockedUri          = _truncate( Trim( parsed.blockedUri ?: "" ), 2000 );
			payload.violatedDirective   = _truncate( Trim( parsed.violatedDirective ?: "" ), 200 );
			payload.effectiveDirective  = _truncate( Trim( parsed.effectiveDirective ?: "" ), 200 );
			payload.disposition         = _truncate( Trim( parsed.disposition ?: "" ), 50 );
			payload.documentUri         = _truncate( Trim( parsed.documentUri ?: "" ), 2000 );
			payload.originalPolicy      = _truncate( Trim( parsed.originalPolicy ?: "" ), 2000 );
			payload.statusCode          = Val( parsed.statusCode ?: 0 );
			payload.sample              = _truncate( Trim( parsed.sample ?: "" ), 500 );

			if ( !Len( payload.violatedDirective ) ) {
				return {};
			}
		}

		return payload;
	}

	public void function captureFromBrowser( required struct payload ) {
		var sentryClient = _getSentryClient();

		if ( IsNull( sentryClient ) ) {
			return;
		}

		sentryClient.captureJsException(
			  error   = arguments.payload
			, surface = arguments.payload.surface ?: "frontend"
		);
	}

// private
	private any function _getSentryClient() {
		var apiKey = _getApiKey();

		if ( Len( Trim( apiKey ) ) ) {
			return new SentryClient(
				  apiKey      = apiKey
				, environment = _getEnvironment()
				, appVersion  = _getAppVersion()
			);
		}
	}

	private string function _getApiKey() {
		return application.SENTRY_API_KEY ?: ( application.injectedConfig.SENTRY_API_KEY ?: "" );
	}

	private string function _getEnvironment() {
		return application.SENTRY_ENVIRONMENT ?: ( application.injectedConfig.SENTRY_ENVIRONMENT ?: "" );
	}

	private string function _getAppVersion() {
		return application.SENTRY_APP_VERSION ?: ( application.injectedConfig.SENTRY_APP_VERSION ?: "" );
	}

	private string function _truncate( required string value, required numeric maxLen ) {
		if ( Len( arguments.value ) <= arguments.maxLen ) {
			return arguments.value;
		}

		return Left( arguments.value, arguments.maxLen );
	}

}
