component extends="testbox.system.BaseSpec" {

	function run() {
		describe( "buildJsExceptionPacket()", function() {
			it( "builds a javascript platform packet with surface tag and safe request context", function() {
				var sentryClient = _newClient();
				var packet       = sentryClient.buildJsExceptionPacket(
					  error   = {
						  message  = "Cannot read property x"
						, type     = "TypeError"
						, stack    = "TypeError: Cannot read property x#Chr( 10 )#    at doThing (https://example.com/app.js:12:8)"
						, filename = "https://example.com/app.js"
						, lineno   = 12
						, colno    = 8
						, url      = "https://example.com/admin/"
					  }
					, surface = "admin"
				);

				expect( packet.platform ).toBe( "javascript" );
				expect( packet.logger ).toBe( "raven-presidecms-js" );
				expect( packet.tags.surface ).toBe( "admin" );
				expect( packet.exception.type ).toBe( "TypeError" );
				expect( packet.exception.value ).toBe( "Cannot read property x" );
				expect( packet.request.url ).toBe( "https://example.com/admin/" );
				expect( StructKeyExists( packet.request, "cookies" ) ).toBeFalse();
				expect( StructKeyExists( packet.request, "data" ) ).toBeFalse();
				expect( ArrayLen( packet.exception.stacktrace.frames ) ).toBeGT( 0 );
			} );

			it( "falls back to filename and lineno when no stack is present", function() {
				var sentryClient = _newClient();
				var packet       = sentryClient.buildJsExceptionPacket( error={
					  message  = "Inline boom"
					, filename = "/assets/x.js"
					, lineno   = 3
					, colno    = 1
					, url      = "https://example.com/"
				} );

				expect( packet.culprit ).toBe( "/assets/x.js" );
				expect( packet.exception.stacktrace.frames[ 1 ].lineno ).toBe( 3 );
				expect( packet.exception.stacktrace.frames[ 1 ].filename ).toBe( "/assets/x.js" );
			} );

			it( "adds CSP tags and extras for a SecurityPolicyViolation", function() {
				var sentryClient = _newClient();
				var packet       = sentryClient.buildJsExceptionPacket(
					  error   = {
						  message            = "CSP violation: script-src-elem blocked https://evil.example/x.js"
						, type               = "SecurityPolicyViolation"
						, blockedUri         = "https://evil.example/x.js"
						, violatedDirective  = "script-src-elem"
						, effectiveDirective = "script-src-elem"
						, disposition        = "enforce"
						, documentUri        = "https://example.com/"
						, originalPolicy     = "default-src 'self'"
						, url                = "https://example.com/"
					  }
					, surface = "frontend"
				);

				expect( packet.exception.type ).toBe( "SecurityPolicyViolation" );
				expect( packet.tags.csp_directive ).toBe( "script-src-elem" );
				expect( packet.tags.csp_disposition ).toBe( "enforce" );
				expect( packet.extra[ "CSP blocked URI" ] ).toBe( "https://evil.example/x.js" );
				expect( packet.extra[ "CSP original policy" ] ).toBe( "default-src 'self'" );
			} );
		} );
	}

	private any function _newClient() {
		return CreateObject( "component", "sentry.services.errors.SentryClient" ).init(
			  apiKey      = "https://public@sentry.example.com/1"
			, environment = "test"
			, appVersion  = "1.0.0"
		);
	}

}
