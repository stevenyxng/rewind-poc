// Firebase web config: Console → Project settings → Your apps → Web app. These values are
// public identifiers, not secrets; access is enforced by firestore.rules.
export const firebaseConfig = {
  apiKey: "REPLACE_ME",
  authDomain: "REPLACE_ME.firebaseapp.com",
  projectId: "REPLACE_ME",
  appId: "REPLACE_ME",
};

// Must match isAdmin() in firestore.rules.
export const ADMIN_EMAILS = [
  "dagmawisamson312@gmail.com",
  "kchen2461@gmail.com",
  "stevenyxng@gmail.com",
];
