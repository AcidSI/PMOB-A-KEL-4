importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');

firebase.initializeApp({
  "apiKey": "AIzaSyBIeMIleq4ZqbrF4KKvy6hPk7ToBDlcWoc",
  "appId": "1:921852036002:web:0539cd84b42073b5e1a8fb",
  "messagingSenderId": "921852036002",
  "projectId": "findit-c4c72",
  "authDomain": "findit-c4c72.firebaseapp.com",
  "storageBucket": "findit-c4c72.firebasestorage.app",
  "measurementId": "G-46P9ECR8JQ"
});

const messaging = firebase.messaging();
