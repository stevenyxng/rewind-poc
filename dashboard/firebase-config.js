// Firebase web config: Console → Project settings → Your apps → Web app. These values are
// public identifiers, not secrets; access is enforced by firestore.rules.
export const firebaseConfig = {
  apiKey: "AIzaSyC6YR-4zq5k9csHclywEBxtzqpWb5k2egk",
  authDomain: "rewind-poc-b917b.firebaseapp.com",
  projectId: "rewind-poc-b917b",
  storageBucket: "rewind-poc-b917b.firebasestorage.app",
  messagingSenderId: "655832262703",
  appId: "1:655832262703:web:d171b90e2a2951b6c43eda",
};

// Must match isAdmin() in firestore.rules.
export const ADMIN_EMAILS = [
  "dagmawisamson312@gmail.com",
  "kchen2461@gmail.com",
  "stevenyxng@gmail.com",
];
