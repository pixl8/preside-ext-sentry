component extends="coldbox.system.Interceptor" {

	property name="systemConfigurationService" inject="delayedInjector:systemConfigurationService";
	property name="sentryJsErrorService"       inject="delayedInjector:sentryJsErrorService";

	public void function configure() {}

	public void function preLayoutRender( event, interceptData={} ) {
		if ( !sentryJsErrorService.isConfigured() ) {
			return;
		}

		var layout  = Trim( interceptData.layout ?: "" );
		var surface = "";

		if ( layout == "admin" ) {
			surface = "admin";
		} else if ( !event.isAdminRequest() && Len( layout ) ) {
			surface = "frontend";
		}

		if ( !Len( surface ) || !sentryJsErrorService.isJsReportingEnabled( surface ) ) {
			return;
		}

		event.include( "/js/sentry/errorReporter/" )
		     .includeData( {
			  sentryJsReportUrl = event.buildLink( linkto="sentry.js" )
			, sentryJsSurface   = surface
		} );
	}

}
