component {

	property name="sentryJsErrorService" inject="sentryJsErrorService";

	/**
	 * Receives browser JavaScript error reports and forwards them to Sentry
	 * using server-side credentials. The browser never sees the DSN.
	 */
	public void function js( event, rc, prc ) {
		event.cachePage( false );
		event.preventPageCache();

		if ( UCase( event.getHttpMethod() ) != "POST" ) {
			event.renderData( type="text", data="", statusCode=405 );
			return;
		}

		var rawBody = event.getHTTPContent();
		var payload = sentryJsErrorService.parseAndValidatePayload( rawBody );

		if ( StructIsEmpty( payload ) ) {
			event.renderData( type="text", data="", statusCode=400 );
			return;
		}

		var surface = payload.surface ?: "";
		if ( !sentryJsErrorService.isJsReportingEnabled( surface ) ) {
			event.renderData( type="text", data="", statusCode=204 );
			return;
		}

		try {
			sentryJsErrorService.captureFromBrowser( payload );
		} catch ( any e ) {
			// Swallow forwarding failures so the page is unaffected
		}

		event.renderData( type="text", data="", statusCode=204 );
	}

}
