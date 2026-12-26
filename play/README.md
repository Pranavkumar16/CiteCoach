# Thinkly Android release 1.0.0

The launcher label is Thinkly. The internal build code is 28. This source uses the proposed Google Play package com.thinkly.offline. Confirm it is available before the first upload. The standalone testing APK has a separate application ID, com.thinkly.offline.separate. Keep it installed if it contains data you need. Play installations will start with separate storage.

## Product setup

Use the one-time product ID thinkly_pro_lifetime with one permanent, non-consumable buy option. Set the Singapore price to SGD 29.99. Confirm other markets and their prices before enabling them. The app requests the current local price from Play and checks it again before checkout. It never consumes the purchase. This release always uses Google Play for checkout and restoration. The product price must be configured in Play Console.

1. Register and verify a developer account, complete the payments profile and create a free app with in-app purchases. Keep the upload keystore and backups private.
2. Use the Play App Signing process. Supply THINKLY_KEYSTORE, THINKLY_KEY_ALIAS, THINKLY_KEY_PASSWORD, THINKLY_STORE_PASSWORD and THINKLY_CERT_SHA256 to scripts/play-bundle.sh. Use the upload certificate fingerprint in lowercase without separators. Branch CI compiles an unsigned release bundle without access to signing credentials. Use the local release script to sign the upload. Set BUNDLETOOL_JAR locally to enable bundle validation and the 16 KB alignment check.
3. If necessary, upload an initial internal bundle without THINKLY_PLAY_PUBLIC_KEY to register the package. Checkout stays off. Configure the product and add the app's Base64 licensing public key as THINKLY_PLAY_PUBLIC_KEY. Increment the version code before uploading a second bundle and update the build checks accordingly.
4. Test a Play-installed bundle using license testers. Cover successful checkout, cancellation, pending approval, account change, interrupted acknowledgement, offline launch, refund, restore and reinstallation. Verify the Pro limits and reminders on a physical Android device. The client checks the Play signature, package and product identity. For stronger fraud protection, use a trusted backend to validate purchase tokens and handle revocation before production.
5. Provide a public privacy policy and add its link in Settings and the listing. Review actual SDK data use, permissions, optional website reading and search, model downloads and billing. Complete Play data safety, content rating, audience, app access, support contact and any applicable AI content reporting requirements. Capture real screenshots and a feature graphic. Review the draft listing against the tested build before publishing.
6. For a new personal account, complete the required closed test and apply for production access. Review all Play Console checks before rollout.

The Play billing implementation needs Android compilation, license testing and verification against the configured product. This source archive contains no signing credentials or store approval.
