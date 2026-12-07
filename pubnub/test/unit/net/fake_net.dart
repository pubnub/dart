import 'dart:async';
import 'dart:convert';
import 'package:pool/pool.dart';
import 'package:pubnub/core.dart';

class MockException extends PubNubException {
  MockException(String message) : super(message);
}

class FakeRequestHandler extends IRequestHandler {
  final FakeNetworkingModule module;
  final Mock mock;
  final PoolResource resource;

  FakeRequestHandler(this.module, this.mock, this.resource);

  @override
  Future<IResponse> response(Request request) {
    var actualUri = prepareUri(module.getOrigin(), request.uri ?? Uri());
    var expectedUri =
        prepareUri(module.getOrigin(), Uri.parse(mock.request.path));

    var doesMethodMatch =
        mock.request.method.toUpperCase() == request.type.method.toUpperCase();

    String? body;
    var requestBody = request.body;
    if (requestBody is String) {
      body = requestBody;
    } else if (requestBody == null) {
      body = null;
    } else {
      body = json.encode(requestBody);
    }

    String? mockBody;
    if (request.body is String) {
      mockBody = mock.request.body;
    } else if (request.body == null) {
      mockBody = null;
    } else {
      mockBody = json.encode(json.decode(mock.request.body));
    }

    var doesBodyMatch = mockBody == body || _jsonEquals(mockBody, body);

    var headerMismatches = _compareHeaders(request.headers ?? {});
    var doesHeadersMatch = headerMismatches.isEmpty;

    var doesUriMatch = _compareUris(expectedUri, actualUri);

    return Future.microtask(() {
      resource.release();

      if (doesMethodMatch &&
          doesBodyMatch &&
          doesUriMatch &&
          doesHeadersMatch) {
        if (mock.response.statusCode < 200 || mock.response.statusCode > 299) {
          throw RequestFailureException(mock.response,
              statusCode: mock.response.statusCode);
        } else {
          return mock.response;
        }
      } else {
        var exceptionBody = '';

        if (!doesMethodMatch) {
          exceptionBody +=
              '\n* method:\n| EXPECTED: ${mock.request.method.toUpperCase()}\n| ACTUAL:   ${request.type.method.toUpperCase()}';
        }
        if (!doesUriMatch) {
          exceptionBody +=
              '\n* uri:\n| EXPECTED: $expectedUri\n| ACTUAL:   $actualUri';
        }
        if (!doesBodyMatch) {
          exceptionBody +=
              '\n* body:\n| EXPECTED:\n$mockBody\n| ACTUAL:\n$body';
        }
        if (!doesHeadersMatch) {
          exceptionBody += '\n* headers:\n${headerMismatches.join('\n')}';
        }

        throw MockException(
            'mock request does not match the expected request $exceptionBody');
      }
    });
  }

  @override
  void cancel([dynamic reason]) {}

  @override
  bool get isCancelled => false;

  /// Compares request headers against the expected and absent headers of the
  /// mock. Header names are case insensitive. Returns the mismatches.
  List<String> _compareHeaders(Map<String, String> actual) {
    var lowerCased = {
      for (var entry in actual.entries) entry.key.toLowerCase(): entry.value
    };
    var mismatches = <String>[];

    mock.request.headers.forEach((name, values) {
      var expected = values.join(',');
      var value = lowerCased[name.toLowerCase()];
      if (value != expected) {
        mismatches.add('| $name EXPECTED: $expected | ACTUAL: $value');
      }
    });

    for (var name in mock.request.absentHeaders) {
      if (lowerCased.containsKey(name.toLowerCase())) {
        mismatches.add(
            '| $name EXPECTED: absent | ACTUAL: ${lowerCased[name.toLowerCase()]}');
      }
    }

    return mismatches;
  }

  /// Compares two JSON documents ignoring the order of object keys.
  bool _jsonEquals(String? expected, String? actual) {
    if (expected == null || actual == null) return false;
    try {
      return _deepEquals(json.decode(expected), json.decode(actual));
    } on FormatException {
      return false;
    }
  }

  bool _deepEquals(dynamic a, dynamic b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (var key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  /// Compare two URIs ignoring query parameter ordering
  bool _compareUris(Uri expected, Uri actual) {
    // Compare scheme, host, port, and path
    if (expected.scheme != actual.scheme ||
        expected.host != actual.host ||
        expected.port != actual.port ||
        expected.path != actual.path) {
      return false;
    }

    // Compare query parameters (ignoring order)
    var expectedParams = expected.queryParameters;
    var actualParams = actual.queryParameters;

    if (expectedParams.length != actualParams.length) {
      return false;
    }

    for (var key in expectedParams.keys) {
      if (!actualParams.containsKey(key) ||
          expectedParams[key] != actualParams[key]) {
        return false;
      }
    }

    return true;
  }
}

class MockRequest {
  final String method;
  final String path;
  final dynamic body;
  final Map<String, List<String>> headers;

  /// Names of headers that must not be sent.
  final Set<String> absentHeaders;

  const MockRequest(this.method, this.path,
      [this.headers = const {}, this.body, this.absentHeaders = const {}]);
}

class MockResponse implements IResponse {
  final dynamic body;

  @override
  final Map<String, List<String>> headers;

  @override
  final int statusCode;

  const MockResponse(
      {this.body, this.headers = const {}, required this.statusCode});

  @override
  List<int> get byteList => body;

  @override
  String get text => body;
}

class Mock {
  final MockRequest request;
  final MockResponse response;

  Mock(this.request, this.response);
}

class MockBuilder {
  final List<Mock> _queue;
  final MockRequest _request;

  MockBuilder(this._queue, this._request);

  void then({
    Map<String, List<String>> headers = const {},
    dynamic body,
    required int status,
    MockResponse? response,
  }) {
    var mock = Mock(
        _request,
        response ??
            MockResponse(statusCode: status, body: body, headers: headers));

    _queue.add(mock);
  }
}

List<Mock> _queue = [];

MockBuilder when({
  required String method,
  required String path,
  Map<String, List<String>> headers = const {},
  dynamic body,
  Set<String> absentHeaders = const {},
  MockRequest? request,
}) {
  return MockBuilder(_queue,
      request ?? MockRequest(method, path, headers, body, absentHeaders));
}

class FakeNetworkingModule implements INetworkingModule {
  final Pool _pool = Pool(2);

  /// When set, [getOrigin] returns this Uri instead of the default origin.
  final Uri? origin;

  FakeNetworkingModule({this.origin}) {
    _queue.clear();
  }

  @override
  Future<IRequestHandler> handler() async {
    var resource = await _pool.request();

    if (_queue.isEmpty) {
      resource.release();
      throw MockException('set up the mock first');
    }

    return FakeRequestHandler(this, _queue.removeAt(0), resource);
  }

  @override
  void register(Core core) {}

  @override
  Uri getOrigin() {
    return origin ??
        Uri(
          scheme: 'https',
          host: 'ps.pndsn.com',
          queryParameters: {'pnsdk': 'PubNub-Dart/${Core.version}'},
        );
  }
}
