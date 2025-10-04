import 'dart:async';
import 'package:dio/dio.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class OfflineRequest {
  final String method;
  final String path;
  final Map<String, dynamic>? headers;
  final dynamic body;
  int retries;

  OfflineRequest({
    required this.method,
    required this.path,
    this.headers,
    this.body,
    this.retries = 0,
  });

  Map<String, dynamic> toJson() => {
    "method": method,
    "path": path,
    "headers": headers,
    "body": body,
    "retries": retries,
  };

  factory OfflineRequest.fromJson(Map<String, dynamic> json) {
    return OfflineRequest(
      method: json['method'],
      path: json['path'],
      headers: (json['headers'] as Map?)?.cast<String, dynamic>(),
      body: json['body'],

      retries: json['retries'] ?? 0,
    );
  }
}

typedef RequestStorage = Future<void> Function(OfflineRequest request);
typedef LoadRequests = Future<List<OfflineRequest>> Function();
typedef DeleteRequest = Future<void> Function(OfflineRequest request);

class OfflineQueueInterceptor extends Interceptor {
  final Dio dio;
  final RequestStorage saveRequest;
  final LoadRequests loadRequests;
  final DeleteRequest deleteRequest;
  final int maxRetries;
  final int maxQueueSize;
  final List<String> methodsToQueue;

  OfflineQueueInterceptor({
    required this.dio,
    required this.saveRequest,
    required this.loadRequests,
    required this.deleteRequest,
    this.maxRetries = 3,
    this.maxQueueSize = 100,
    this.methodsToQueue = const ["POST", "PUT", "DELETE"],
  });

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final connectivity = await Connectivity().checkConnectivity();

    if ((!connectivity.contains(ConnectivityResult.wifi) &&
            !connectivity.contains(ConnectivityResult.mobile)) ||
        methodsToQueue.contains(options.method)) {
      final req = OfflineRequest(
        method: options.method,
        path: options.path,
        headers: options.headers,
        body: options.data,
      );

      await saveRequest(req);

      return handler.resolve(
        Response(
          requestOptions: options,
          statusCode: 200,
          data: {
            "offline": true,
            "message": "Request saved offline, will sync later",
          },
        ),
      );
    } else {
      return super.onRequest(options, handler);
    }
  }

  Future<void> replayQueuedRequests() async {
    final connectivity = await Connectivity().checkConnectivity();
    if (!connectivity.contains(ConnectivityResult.wifi) &&
        !connectivity.contains(ConnectivityResult.mobile)) {
      return;
    }

    final requests = await loadRequests();

    for (final req in requests) {
      try {
        await dio.request(
          req.path,
          data: req.body,
          options: Options(method: req.method, headers: req.headers),
        );
        await deleteRequest(req);
      } catch (e) {
        req.retries++;
        if (req.retries > maxRetries) {
          await deleteRequest(req);
        } else {
          await saveRequest(req);
        }
      }
    }
  }
}
