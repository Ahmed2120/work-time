const { onValueCreated, onValueWritten } = require("firebase-functions/v2/database");
const admin = require("firebase-admin");

admin.initializeApp();

/**
 * Automatically sends an FCM push notification whenever an admin creates
 * a targeted alert under /user_alerts/{uuid}/{alertId}.
 */
exports.sendTargetedPushNotification = onValueCreated(
  "/user_alerts/{uuid}/{alertId}",
  async (event) => {
    const { uuid, alertId } = event.params;
    const alertData = event.data.val();

    if (!alertData || alertData.isRead === true) {
      return null;
    }

    const tokenSnap = await admin
      .database()
      .ref(`/devices/${uuid}/fcmToken`)
      .once("value");
    const fcmToken = tokenSnap.val();

    if (!fcmToken || typeof fcmToken !== "string") {
      console.log(`No fcmToken found for device ${uuid}; skipping push.`);
      return null;
    }

    const title = alertData.title || "تنبيه جديد من عُمَّالي 🔔";
    const body = alertData.message || "";

    const message = {
      token: fcmToken,
      notification: {
        title,
        body,
      },
      data: {
        alertId: String(alertId),
        type: "targeted",
        actionUrl: String(alertData.actionUrl || ""),
      },
      android: {
        priority: "high",
        notification: {
          channelId: "attendance_reminder_channel_v2",
          sound: "default",
        },
      },
      apns: {
        payload: {
          aps: {
            sound: "default",
          },
        },
      },
    };

    try {
      const response = await admin.messaging().send(message);
      console.log(`Push sent to ${uuid} (${alertId}): ${response}`);
    } catch (error) {
      console.error(`Error sending push to ${uuid}:`, error);
      // Clean up invalid/unregistered tokens
      if (
        error.code === "messaging/registration-token-not-registered" ||
        error.code === "messaging/invalid-registration-token"
      ) {
        await admin.database().ref(`/devices/${uuid}/fcmToken`).remove();
      }
    }

    return null;
  }
);

/**
 * Automatically sends an FCM topic push notification ('all_users')
 * whenever an admin publishes a broadcast alert under /broadcast_alert.
 */
exports.sendBroadcastPushNotification = onValueWritten(
  "/broadcast_alert",
  async (event) => {
    const after = event.data.after.val();
    if (!after || !after.title || after.active === false) {
      return null;
    }

    const before = event.data.before.val();
    if (before && before.id && after.id && before.id === after.id) {
      return null;
    }

    const message = {
      topic: "all_users",
      notification: {
        title: after.title,
        body: after.message || "",
      },
      data: {
        alertId: String(after.id || "broadcast"),
        type: "broadcast",
        actionUrl: String(after.actionUrl || ""),
      },
      android: {
        priority: "high",
        notification: {
          channelId: "attendance_reminder_channel_v2",
          sound: "default",
        },
      },
      apns: {
        payload: {
          aps: {
            sound: "default",
          },
        },
      },
    };

    try {
      const response = await admin.messaging().send(message);
      console.log(`Broadcast push sent (${after.id}): ${response}`);
    } catch (error) {
      console.error("Error sending broadcast push:", error);
    }

    return null;
  }
);
