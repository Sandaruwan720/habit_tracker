import 'dart:io';

/// Native `dart:io` network exception check for Android, iOS, and Windows.
bool isPlatformSocketException(Object error) =>
    error is SocketException || error is HandshakeException;
