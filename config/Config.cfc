component {

	public void function configure( required struct config ) {
		var conf = arguments.config;

		conf.interceptors = conf.interceptors ?: [];
		ArrayPrepend( conf.interceptors, {
			  class      = "app.extensions.preside-ext-sentry.interceptors.SentryJsInterceptor"
			, properties = {}
		} );
	}

}
