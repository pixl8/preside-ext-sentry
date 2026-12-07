( function( window, document ) {
	"use strict";

	var cfg = ( window.cfrequest || {} );
	var reportUrl = cfg.sentryJsReportUrl || "";
	var surface = cfg.sentryJsSurface || "";
	var recent = {};
	var dedupeMs = 5000;

	if ( !reportUrl || !surface ) {
		return;
	}

	function send( payload ) {
		var key = ( payload.message || "" ) + "|" + ( payload.filename || "" ) + "|" + ( payload.lineno || 0 ) + "|" + ( payload.blockedUri || "" );
		var now = Date.now();

		if ( recent[ key ] && ( now - recent[ key ] ) < dedupeMs ) {
			return;
		}
		recent[ key ] = now;

		payload.surface = surface;
		payload.url = payload.url || window.location.href;

		var body = JSON.stringify( payload );

		try {
			if ( window.fetch ) {
				fetch( reportUrl, {
					method: "POST",
					headers: { "Content-Type": "application/json" },
					body: body,
					credentials: "same-origin",
					keepalive: true
				} ).catch( function() {} );
				return;
			}
		} catch ( e ) {}

		try {
			if ( navigator.sendBeacon && navigator.sendBeacon( reportUrl, new Blob( [ body ], { type: "application/json" } ) ) ) {
				return;
			}
		} catch ( e ) {}

		try {
			var xhr = new XMLHttpRequest();
			xhr.open( "POST", reportUrl, true );
			xhr.setRequestHeader( "Content-Type", "application/json" );
			xhr.send( body );
		} catch ( e ) {}
	}

	function fromError( err, fallbackMessage ) {
		var payload = {
			message: fallbackMessage || "Unknown JavaScript error",
			type: "Error",
			stack: "",
			filename: "",
			lineno: 0,
			colno: 0
		};

		if ( err && typeof err === "object" ) {
			payload.message = err.message || payload.message;
			payload.type = err.name || payload.type;
			payload.stack = err.stack || "";
		} else if ( typeof err === "string" && err.length ) {
			payload.message = err;
		}

		return payload;
	}

	function fromCspViolation( event ) {
		var violated = event.violatedDirective || event.effectiveDirective || "unknown";
		var blocked = event.blockedURI || "";
		var message = "CSP violation: " + violated;
		if ( blocked ) {
			message += " blocked " + blocked;
		}

		return {
			message: message,
			type: "SecurityPolicyViolation",
			stack: "",
			filename: event.sourceFile || "",
			lineno: event.lineNumber || 0,
			colno: event.columnNumber || 0,
			url: event.documentURI || window.location.href,
			blockedUri: blocked,
			violatedDirective: violated,
			effectiveDirective: event.effectiveDirective || "",
			disposition: event.disposition || "",
			documentUri: event.documentURI || "",
			originalPolicy: event.originalPolicy || "",
			statusCode: event.statusCode || 0,
			sample: event.sample || ""
		};
	}

	window.addEventListener( "error", function( event ) {
		try {
			var payload;

			if ( event.error ) {
				payload = fromError( event.error, event.message );
			} else {
				payload = {
					message: event.message || "Unknown JavaScript error",
					type: "Error",
					stack: "",
					filename: event.filename || "",
					lineno: event.lineno || 0,
					colno: event.colno || 0
				};
			}

			if ( event.filename ) {
				payload.filename = payload.filename || event.filename;
			}
			if ( event.lineno ) {
				payload.lineno = payload.lineno || event.lineno;
			}
			if ( event.colno ) {
				payload.colno = payload.colno || event.colno;
			}

			send( payload );
		} catch ( e ) {}
	} );

	window.addEventListener( "unhandledrejection", function( event ) {
		try {
			var reason = event.reason;
			send( fromError( reason, "Unhandled promise rejection" ) );
		} catch ( e ) {}
	} );

	document.addEventListener( "securitypolicyviolation", function( event ) {
		try {
			send( fromCspViolation( event ) );
		} catch ( e ) {}
	} );

} )( window, document );
