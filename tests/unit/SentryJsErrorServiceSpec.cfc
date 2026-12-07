component extends="testbox.system.BaseSpec" {

	function run() {
		describe( "parseAndValidatePayload()", function() {
			it( "returns a normalised payload for a valid browser error report", function() {
				var service = _newService();
				var raw     = SerializeJson( {
					  message  = "Boom"
					, type     = "TypeError"
					, stack    = "at foo (app.js:1:2)"
					, filename = "app.js"
					, lineno   = 10
					, colno    = 4
					, url      = "https://example.com/page"
					, surface  = "admin"
				} );

				var payload = service.parseAndValidatePayload( raw );

				expect( payload.message ).toBe( "Boom" );
				expect( payload.type ).toBe( "TypeError" );
				expect( payload.surface ).toBe( "admin" );
				expect( payload.filename ).toBe( "app.js" );
				expect( payload.lineno ).toBe( 10 );
				expect( payload.colno ).toBe( 4 );
				expect( payload.url ).toBe( "https://example.com/page" );
			} );

			it( "returns an empty struct for an empty body", function() {
				expect( _newService().parseAndValidatePayload( "" ) ).toBe( {} );
			} );

			it( "returns an empty struct for non-JSON content", function() {
				expect( _newService().parseAndValidatePayload( "not-json" ) ).toBe( {} );
			} );

			it( "returns an empty struct when message is missing", function() {
				var raw = SerializeJson( { surface="frontend", type="Error" } );

				expect( _newService().parseAndValidatePayload( raw ) ).toBe( {} );
			} );

			it( "returns an empty struct for an unknown surface", function() {
				var raw = SerializeJson( { message="Boom", surface="mobile" } );

				expect( _newService().parseAndValidatePayload( raw ) ).toBe( {} );
			} );

			it( "returns an empty struct when the body exceeds the size limit", function() {
				var service = _newService();
				var raw     = SerializeJson( {
					  message = "Boom"
					, surface = "frontend"
					, stack   = RepeatString( "x", 40000 )
				} );

				expect( service.parseAndValidatePayload( raw ) ).toBe( {} );
			} );

			it( "returns a normalised CSP violation payload", function() {
				var raw = SerializeJson( {
					  message             = "CSP violation: script-src-elem blocked https://evil.example/x.js"
					, type                = "SecurityPolicyViolation"
					, surface             = "frontend"
					, blockedUri          = "https://evil.example/x.js"
					, violatedDirective   = "script-src-elem"
					, effectiveDirective  = "script-src-elem"
					, disposition         = "enforce"
					, documentUri         = "https://example.com/"
					, originalPolicy      = "default-src 'self'"
					, statusCode          = 0
					, filename            = "https://example.com/app.js"
					, lineno              = 12
					, colno               = 3
					, url                 = "https://example.com/"
				} );
				var payload = _newService().parseAndValidatePayload( raw );

				expect( payload.type ).toBe( "SecurityPolicyViolation" );
				expect( payload.violatedDirective ).toBe( "script-src-elem" );
				expect( payload.blockedUri ).toBe( "https://evil.example/x.js" );
				expect( payload.disposition ).toBe( "enforce" );
				expect( payload.surface ).toBe( "frontend" );
			} );

			it( "returns an empty struct for a CSP payload without a violated directive", function() {
				var raw = SerializeJson( {
					  message    = "CSP violation"
					, type       = "SecurityPolicyViolation"
					, surface    = "frontend"
					, blockedUri = "https://evil.example/x.js"
				} );

				expect( _newService().parseAndValidatePayload( raw ) ).toBe( {} );
			} );
		} );

		describe( "isJsReportingEnabled()", function() {
			it( "returns false when Sentry is not configured", function() {
				var service = _newService();

				prepareMock( service );
				service.$( "isConfigured", false );

				expect( service.isJsReportingEnabled( "admin" ) ).toBeFalse();
			} );

			it( "defaults to enabled when the system setting is empty", function() {
				var service = _newService();
				var config  = createStub();

				prepareMock( service );
				service.$( "isConfigured", true );
				config.$( "getSetting", "" );
				service.$property( propertyName="systemConfigurationService", mock=config );

				expect( service.isJsReportingEnabled( "admin" ) ).toBeTrue();
				expect( service.isJsReportingEnabled( "frontend" ) ).toBeTrue();
			} );

			it( "returns false when the surface toggle is disabled", function() {
				var service = _newService();
				var config  = createStub();

				prepareMock( service );
				service.$( "isConfigured", true );
				config.$( "getSetting", "0" );
				service.$property( propertyName="systemConfigurationService", mock=config );

				expect( service.isJsReportingEnabled( "admin" ) ).toBeFalse();
			} );

			it( "returns false for an unsupported surface", function() {
				var service = _newService();

				prepareMock( service );
				service.$( "isConfigured", true );

				expect( service.isJsReportingEnabled( "mobile" ) ).toBeFalse();
			} );
		} );
	}

	private any function _newService() {
		return CreateObject( "component", "sentry.services.errors.SentryJsErrorService" );
	}

}
