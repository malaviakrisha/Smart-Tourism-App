# Local authorization checks

These rules are a **review candidate**, not deployed rules. They are intentionally outside the project's Firebase configuration. Do not publish them or point any test at a real project. The suite exercises only synthetic users of the isolated demo project on loopback. It resets that emulator's test data.

1. With Java 21 and a local Firebase CLI emulator installation, start the Firestore emulator on **127.0.0.1:8185** using demo project **demo-smart-tourism-rules**. For a pre-downloaded official emulator JAR, use a separate terminal: `java -jar /path/to/cloud-firestore-emulator.jar --host 127.0.0.1 --port 8185 --project_id demo-smart-tourism-rules`.
2. In a fresh temporary folder outside the repo, copy only `firestore.rules` and `firestore_test.mjs`. With Node 22+ run `npm install --ignore-scripts --no-save @firebase/rules-unit-testing@5.0.0 firebase@12.7.0`, then `node --test firestore_test.mjs`.
3. Stop your local emulator when done. No Firebase login, Cloud API key, live database or billing is required.

The trusted setup step seeds a test admin; accounts created from the app can only be travellers or artists. Before real use, a trusted operator must verify existing roles and credentials, audit legacy collections and indexes, test the intended deployed rules, and separately approve deployment. Demo access is not an entitlement or payment verification. Legacy trips and queued items are not bulk-migrated.
