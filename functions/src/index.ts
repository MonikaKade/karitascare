import { initializeApp } from "firebase-admin/app";
import { setGlobalOptions } from "firebase-functions/v2";

initializeApp();

// Set default region to Jakarta (asia-southeast2) matching Firestore location.
setGlobalOptions({
  region: "asia-southeast2",
  maxInstances: 10,
});

export {
  autoAssignCourier,
  autoAssignStaff,
  createInternalUser,
  resetDailyTaskCounts,
} from "./autoAssign.js";
export { onBookingStatusChanged } from "./notifications.js";
export { claimPromo } from "./promos.js";
