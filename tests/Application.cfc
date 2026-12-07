component {

	this.name = "Sentry Extension Test Suite";

	this.mappings[ "/tests"  ] = ExpandPath( "/" );
	this.mappings[ "/testbox" ] = ExpandPath( "/testbox" );
	this.mappings[ "/sentry" ] = ExpandPath( "../" );

	setting requesttimeout=60000;

}
