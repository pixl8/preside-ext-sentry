component {

// CONSTRUCTOR
	public any function init(
		  required string apiKey
		, required string environment
		, required string appVersion
		,          string sentryProtocolVersion="7"
	) {
		_setCredentials( arguments.apiKey );
		_setEnvironment( arguments.environment );
		_setAppVersion( arguments.appVersion );
		_setProtocolVersion( arguments.sentryProtocolVersion );

		return this;
	}

// PUBLIC API METHODS
	public void function captureException( required struct exception, struct tags={}, struct extraInfo={} ) {
		var e           = arguments.exception;
		var errorType   = ( e.type ?: "Unknown type" ) & " error";
		var sql         = e.sql ?: "";
		var message     = e.message ?: "";
		var detail      = e.detail  ?: "";
		var diagnostics = e.diagnostics  ?: "";
		var fullMessage = Trim( ListAppend( ListAppend( message, detail, " " ), diagnostics, " " ) );
		var packet      = {
			  message = "#errorType#: " & fullMessage
			, level   = "error"
			, culprit = e.tagContext[1].template ?: "unknown"
			, extra   = arguments.extraInfo
			, tags    = StructCopy( arguments.tags )
		};

		packet.extra[ "Java Stacktrace" ] = ListToArray( e.stackTrace ?: "", Chr( 10 ) );
		if ( Len( Trim( sql ) ) ) {
			packet.extra[ "SQL" ] = sql;
		}

		packet.exception = {
			  type       =  errorType
			, value      =  fullMessage
			, stacktrace =  { frames=_convertTagContext( e.tagContext ?: [] ) }
		};

		StructAppend( packet.tags, _autoGenerateErrorTags( packet ) );
		_normaliseTagKeys( packet.tags );
		_apiCall( packet );
	}

	public void function captureJsException(
		  required struct error
		,          string surface   = "frontend"
		,          struct tags      = {}
		,          struct extraInfo = {}
	) {
		_apiCall( buildJsExceptionPacket(
			  error     = arguments.error
			, surface   = arguments.surface
			, tags      = arguments.tags
			, extraInfo = arguments.extraInfo
		) );
	}

	public struct function buildJsExceptionPacket(
		  required struct error
		,          string surface   = "frontend"
		,          struct tags      = {}
		,          struct extraInfo = {}
	) {
		var message  = Trim( arguments.error.message ?: "Unknown JavaScript error" );
		var errorType = Trim( arguments.error.type ?: "Error" );
		var filename = Trim( arguments.error.filename ?: "" );
		var pageUrl  = Trim( arguments.error.url ?: "" );
		var stack    = Trim( arguments.error.stack ?: "" );
		var packet   = {
			  message  = "#errorType#: #message#"
			, level    = "error"
			, platform = "javascript"
			, logger   = "raven-presidecms-js"
			, culprit  = Len( filename ) ? filename : ( Len( pageUrl ) ? pageUrl : "unknown" )
			, extra    = StructCopy( arguments.extraInfo )
			, tags     = StructCopy( arguments.tags )
			, request  = {
				  url     = pageUrl
				, headers = { "User-Agent" = ( cgi.http_user_agent ?: "" ) }
			  }
		};

		packet.tags.surface = arguments.surface;
		if ( Len( stack ) ) {
			packet.extra[ "Stack" ] = ListToArray( stack, Chr( 10 ) );
		}

		if ( errorType == "SecurityPolicyViolation" ) {
			_appendCspContext( packet, arguments.error );
		}

		packet.exception = {
			  type       = errorType
			, value      = message
			, stacktrace = { frames=_convertJsStack(
				  stack    = stack
				, filename = filename
				, lineno   = Val( arguments.error.lineno ?: 0 )
				, colno    = Val( arguments.error.colno ?: 0 )
			) }
		};

		StructAppend( packet.tags, { "Preside Version" = _getPresideVersion() } );
		_normaliseTagKeys( packet.tags );

		return packet;
	}

	private void function _appendCspContext( required struct packet, required struct error ) {
		var violatedDirective  = Trim( arguments.error.violatedDirective ?: "" );
		var effectiveDirective = Trim( arguments.error.effectiveDirective ?: "" );
		var blockedUri         = Trim( arguments.error.blockedUri ?: "" );
		var disposition        = Trim( arguments.error.disposition ?: "" );
		var documentUri        = Trim( arguments.error.documentUri ?: "" );
		var originalPolicy     = Trim( arguments.error.originalPolicy ?: "" );
		var sample             = Trim( arguments.error.sample ?: "" );

		if ( Len( violatedDirective ) ) {
			arguments.packet.tags.csp_directive = violatedDirective;
		}
		if ( Len( disposition ) ) {
			arguments.packet.tags.csp_disposition = disposition;
		}
		if ( Len( blockedUri ) ) {
			arguments.packet.extra[ "CSP blocked URI" ] = blockedUri;
		}
		if ( Len( effectiveDirective ) ) {
			arguments.packet.extra[ "CSP effective directive" ] = effectiveDirective;
		}
		if ( Len( documentUri ) ) {
			arguments.packet.extra[ "CSP document URI" ] = documentUri;
		}
		if ( Len( originalPolicy ) ) {
			arguments.packet.extra[ "CSP original policy" ] = originalPolicy;
		}
		if ( Len( sample ) ) {
			arguments.packet.extra[ "CSP sample" ] = sample;
		}
		if ( Val( arguments.error.statusCode ?: 0 ) ) {
			arguments.packet.extra[ "CSP status code" ] = Val( arguments.error.statusCode );
		}
	}


// PRIVATE HELPERS
	private void function _setCredentials( required string apiKey ) {
		var regex = "^(https?://)(.*)@(.*?)/([1-9][0-9]*)$";

		if ( reFindNoCase( regex, arguments.apiKey ) ) {
			var projectId = ReReplaceNoCase( arguments.apiKey, regex, "\4" );

			_setProjectId( projectId );
			_setEndpoint( ReReplaceNoCase( arguments.apiKey, regex, "\1\3" ) & "/api/#projectId#/store/" );
			_setPublicKey( ListFirst( ReReplaceNoCase( arguments.apiKey, regex, "\2" ), ":" ) );
		}
	}

	private array function _convertTagContext( required array tagContext ) {
		var frames = [];

		for( var tc in arguments.tagContext ) {
			var frame = {
				  filename     = tc.template ?: ""
				, lineno       = Val( tc.line ?: "" )
				, colno        = Val( tc.column ?: "" )
				, abs_path     = ExpandPath( tc.template ?: "/" )
				, context_line = ""
				, pre_context  = []
				, post_context = []
			};

			( tc.codePrintPlain ?: "" ).listToArray( Chr(10) ).each( function( src ){
				var lineNo = Val( src );
				if ( lineNo < Val( tc.line ?: "" ) ) {
					frame.pre_context.append( src );
				} elseif ( lineNo > Val( tc.line ?: "" ) ) {
					frame.post_context.append( src );
				} else {
					frame.context_line = src;
				}
			} );

			frames.prepend( frame );
		}

		return frames;
	}

	private void function _apiCall( required struct packet ) {
		var timeVars = _getTimeVars();

		packet.event_id    = LCase( Replace( CreateUUId(), "-", "", "all" ) );
		packet.timestamp   = timeVars.timeStamp;
		packet.logger      = packet.logger ?: "raven-presidecms";
		packet.project     = _getProjectId();
		packet.server_name = cgi.server_name ?: "unknown";

		if ( !StructKeyExists( packet, "request" ) ) {
			packet.request = _getHttpRequest();
		}

		if ( _useEnvironment() ) {
			packet.environment = _getEnvironment();
		}
		if ( _useAppVersion() ) {
			packet.release = _getAppVersion();
		}

		var jsonPacket = SerializeJson( packet );
		var authHeader = "Sentry sentry_version=#_getProtocolVersion()#, sentry_timestamp=#timeVars.time#, sentry_key=#_getPublicKey()#, sentry_client=raven-presidecms/3.0.0";

		http url=_getEndpoint() method="POST" timeout=10 {
			httpparam type="header" value="application/json" name="Content-Type";
			httpparam type="header" value=authHeader name="X-Sentry-Auth";
			httpparam type="body"   value=jsonPacket;
		}
	}

	private void function _normaliseTagKeys( required struct tags ) {
		for( var tagName in arguments.tags ) {
			if ( Len( tagName ) >= 30 ) {
				arguments.tags[ Left( tagName, 27 ) & "..." ] = arguments.tags[ tagName ];
				StructDelete( arguments.tags, tagName );
			}
		}
	}

	private array function _convertJsStack(
		  required string  stack
		,          string  filename = ""
		,          numeric lineno   = 0
		,          numeric colno    = 0
	) {
		var frames = [];

		if ( Len( Trim( arguments.stack ) ) ) {
			for( var line in ListToArray( arguments.stack, Chr( 10 ) ) ) {
				var frame = _parseJsStackLine( Trim( line ) );
				if ( !StructIsEmpty( frame ) ) {
					ArrayPrepend( frames, frame );
				}
			}
		}

		if ( !ArrayLen( frames ) && ( Len( arguments.filename ) || Val( arguments.lineno ) ) ) {
			ArrayAppend( frames, {
				  filename = arguments.filename
				, lineno   = Val( arguments.lineno )
				, colno    = Val( arguments.colno )
				, function = ""
			} );
		}

		return frames;
	}

	private struct function _parseJsStackLine( required string line ) {
		var chromeMatch = ReFindNoCase(
			  "^\s*at\s+(?:(.+?)\s+)?\(?(.+?):(\d+):(\d+)\)?$"
			, arguments.line
			, 1
			, true
		);

		if ( ArrayLen( chromeMatch.pos ?: [] ) >= 5 && chromeMatch.pos[ 1 ] ) {
			return {
				  function = chromeMatch.len[ 2 ] ? Mid( arguments.line, chromeMatch.pos[ 2 ], chromeMatch.len[ 2 ] ) : ""
				, filename = Mid( arguments.line, chromeMatch.pos[ 3 ], chromeMatch.len[ 3 ] )
				, lineno   = Val( Mid( arguments.line, chromeMatch.pos[ 4 ], chromeMatch.len[ 4 ] ) )
				, colno    = Val( Mid( arguments.line, chromeMatch.pos[ 5 ], chromeMatch.len[ 5 ] ) )
			};
		}

		var geckoMatch = ReFindNoCase(
			  "^(?:(.*?)\@)?(.+?):(\d+):(\d+)$"
			, arguments.line
			, 1
			, true
		);

		if ( ArrayLen( geckoMatch.pos ?: [] ) >= 5 && geckoMatch.pos[ 1 ] ) {
			return {
				  function = geckoMatch.len[ 2 ] ? Mid( arguments.line, geckoMatch.pos[ 2 ], geckoMatch.len[ 2 ] ) : ""
				, filename = Mid( arguments.line, geckoMatch.pos[ 3 ], geckoMatch.len[ 3 ] )
				, lineno   = Val( Mid( arguments.line, geckoMatch.pos[ 4 ], geckoMatch.len[ 4 ] ) )
				, colno    = Val( Mid( arguments.line, geckoMatch.pos[ 5 ], geckoMatch.len[ 5 ] ) )
			};
		}

		return {};
	}

	private struct function _getHttpRequest() {
		var httpRequestData = getHTTPRequestData( false );
		var rq = {
			  data         = FORM
			, cookies      = COOKIE
			, env          = CGI
			, method       = CGI.REQUEST_METHOD
			, headers      = httpRequestData.headers ?: {}
			, query_string = ""
		};
		rq.url = ListFirst( ( httpRequestData.headers['X-Original-URL'] ?: cgi.path_info ), '?' );
		if ( !Len( Trim( rq.url ) ) ) {
			rq.url = request[ "javax.servlet.forward.request_uri" ] ?: "";
			if ( !Len( Trim( rq.url ) ) ) {
				rq.url = ReReplace( ( cgi.request_url ?: "" ), "^https?://(.*?)/(.*?)(\?.*)?$", "/\2" );
			}
		}

		rq.url = ( cgi.server_name ?: "" ) & rq.url;
		rq.url = ( cgi.server_protocol contains "HTTPS" ? "https://" : "http://" ) & rq.url;

		if ( ListLen( httpRequestData.headers['X-Original-URL'] ?: "", "?" ) > 1 ) {
			rq.query_string = ListRest( httpRequestData.headers['X-Original-URL'], "?" );
		}
		if ( !Len( Trim( rq.query_string ) ) ) {
			rq.query_string = request[ "javax.servlet.forward.query_string" ] ?: ( cgi.query_string ?: "" );
		}

		return rq;
	}

	private struct function _getTimeVars() {
		var timeVars = {};

		timeVars.utcNowTime = DateConvert( "Local2utc", Now() );
		timeVars.time       = DateDiff( "s", "January 1 1970 00:00", timeVars.utcNowTime );
		timeVars.timeStamp  = Dateformat( timeVars.utcNowTime, "yyyy-mm-dd" ) & "T" & TimeFormat( timeVars.utcNowTime, "HH:mm:ss" );

		return timeVars;
	}

	private boolean function _useEnvironment() {
		return len( _getEnvironment() );
	}

	private boolean function _useAppVersion() {
		return len( _getAppVersion() );
	}

	private struct function _autoGenerateErrorTags( required struct packet ) {
		var presideVersion = _getPresideVersion();
		var autoTags = { "Preside Version" = presideVersion };

		if ( ReFind( "^[0-9]+\.[0-9]+\.[0-9]+", presideVersion ) ) {
			autoTags[ "Preside Major Version" ] = ReReplace( presideVersion, "^([0-9]+)\.[0-9]+\.[0-9]+.*$", "\1" );
			autoTags[ "Preside Minor Version" ] = ReReplace( presideVersion, "^([0-9]+)\.([0-9]+)\.[0-9]+.*$", "\1.\2" );
		}

		var frames = arguments.packet.exception.stacktrace.frames ?: [];
		for( var frame in frames ) {
			if ( ( frame.abs_path ?: "" ) contains "/application/extensions/" ) {
				var extension = ReReplace( frame.abs_path, "^.*/application/extensions/(.*?)/.*$", "\1" );

				StructAppend( autoTags, _getExtensionDetails( extension ) );
			}
		}

		return autoTags;
	}

	private string function _getPresideVersion() {
		if ( !StructKeyExists( variables, "_presideVersion" ) ) {
			try {
				var manifest = DeserializeJson( FileRead( ExpandPath( "/preside/version.json" ) ) );
				variables._presideVersion = Replace( manifest.version ?: "unknown", "\", "" );
			} catch( any e ) {
				variables._presideVersion = "unknown";
			}
		}

		return variables._presideVersion;

	}

	private struct function _getExtensionDetails( required string extension ) {
		variables._extensionVersionCache = variables._extensionVersionCache ?: {};

		if ( !StructKeyExists( variables._extensionVersionCache, arguments.extension ) ) {
			try {
				var manifest = DeserializeJson( FileRead( ExpandPath( "/app/extensions/#arguments.extension#/manifest.json" ) ) );
				var name = manifest.title ?: Replace( arguments.extension, "preside-ext-", "" );
				variables._extensionVersionCache[ arguments.extension ] = { "#name#" = manifest.version ?: "unknown" };
			} catch( any e ) {
				var name = Replace( arguments.extension, "preside-ext-", "" );
				variables._extensionVersionCache[ arguments.extension ] = { "#name#" = "unknown" };
			}
		}

		return variables._extensionVersionCache[ arguments.extension ];
	}

// GETTERS AND SETTERS
	private string function _getEndpoint() {
		return _endpoint;
	}
	private void function _setEndpoint( required string endpoint ) {
		_endpoint = arguments.endpoint;
	}

	private string function _getPublicKey() {
		return _publicKey;
	}
	private void function _setPublicKey( required string publicKey ) {
		_publicKey = arguments.publicKey;
	}

	private string function _getProjectId() {
		return _projectId;
	}
	private void function _setProjectId( required string projectId ) {
		_projectId = arguments.projectId;
	}

	private any function _getProtocolVersion() {
		return _protocolVersion;
	}
	private void function _setProtocolVersion( required any protocolVersion ) {
		_protocolVersion = arguments.protocolVersion;
	}

	private any function _getEnvironment() {
		return _environment;
	}
	private void function _setEnvironment( required any environment ) {
		_environment = arguments.environment;
	}

	private string function _getAppVersion() {
	    return _appVersion;
	}
	private void function _setAppVersion( required string appVersion ) {
	    _appVersion = arguments.appVersion;
	}
}