# When a Parent Withdraws Consent

This applies only to apps with server accounts: sign-in, sync, or anything else that keeps a person's data on our servers.

## What Happens

When a parent or guardian withdraws consent for one of our apps on their child's device, Apple stops the app from launching there. The app gets no chance to run code, so the app can't tell the server itself. Apple tells the server instead, with an App Store Server Notification (version 2) whose `notificationType` is `RESCIND_CONSENT`.

## What the Server Does

1. **Turn notifications on.** In App Store Connect, under the app's App Information, set the Production and Sandbox Server URLs to the app's notification endpoint, version 2.
2. **Link the account at sign-in.** When the person signs in, the app sends `await AppAccountLink.appTransactionID()` with the sign-in request. The server keeps that ID on the account. It is the App Store's ID for this download, not age data.
3. **Verify the notification.** Decode `signedPayload` and check its signature with Apple's App Store Server Library (Swift, Node, Python, or Java), which checks the certificate chain against Apple's root certificates. Never trust an unverified payload.
4. **Check it is ours.** In the decoded payload, `notificationType` is `RESCIND_CONSENT`, and `data.appData.bundleId` and `data.appData.environment` match the app and the environment the endpoint serves.
5. **Find the account.** Decode and verify `data.appData.signedAppTransactionInfo` and read its `appTransactionId`. Look up every account linked to that ID.
6. **Pause the account.** Stop sync, sign the account's sessions out, and stop sending it anything. Keep its data for as long as the app's privacy policy says. Don't delete it on this notification alone. Legal decides retention.
7. **Answer 200** so Apple doesn't retry. Log only the notification's UUID and the outcome, never age data.

## Testing

On a device in Developer Mode, open Settings, then Developer, then Sandbox Apple Account, then Manage, then Revoke App Consent. Enter the bundle ID and tap Revoke Consent. The sandbox server URL then receives `RESCIND_CONSENT` (Apple's "Testing age assurance in sandbox").
