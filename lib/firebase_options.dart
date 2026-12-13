import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBIeMIleq4ZqbrF4KKvy6hPk7ToBDlcWoc',
    appId: '1:921852036002:web:0539cd84b42073b5e1a8fb',
    messagingSenderId: '921852036002',
    projectId: 'findit-c4c72',
    authDomain: 'findit-c4c72.firebaseapp.com',
    storageBucket: 'findit-c4c72.firebasestorage.app',
    measurementId: 'G-46P9ECR8JQ',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAmBbg0PO8BAuoue_RcuMqrnjXcO19G10k',
    appId: '1:921852036002:android:9a128bea1600eb07e1a8fb',
    messagingSenderId: '921852036002',
    projectId: 'findit-c4c72',
    storageBucket: 'findit-c4c72.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDYevRjc-kRTGThjV0ywTWMQKAkxUot_Eo',
    appId: '1:921852036002:ios:9be72e187df8c94ee1a8fb',
    messagingSenderId: '921852036002',
    projectId: 'findit-c4c72',
    storageBucket: 'findit-c4c72.firebasestorage.app',
    iosBundleId: 'com.findit.findIt',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyDYevRjc-kRTGThjV0ywTWMQKAkxUot_Eo',
    appId: '1:921852036002:ios:9be72e187df8c94ee1a8fb',
    messagingSenderId: '921852036002',
    projectId: 'findit-c4c72',
    storageBucket: 'findit-c4c72.firebasestorage.app',
    iosBundleId: 'com.findit.findIt',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBIeMIleq4ZqbrF4KKvy6hPk7ToBDlcWoc',
    appId: '1:921852036002:web:664016c08fb08e4fe1a8fb',
    messagingSenderId: '921852036002',
    projectId: 'findit-c4c72',
    authDomain: 'findit-c4c72.firebaseapp.com',
    storageBucket: 'findit-c4c72.firebasestorage.app',
    measurementId: 'G-PZ79DFE70L',
  );
}
