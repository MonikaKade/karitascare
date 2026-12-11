import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

const db = getFirestore();

interface ClaimPromoRequest {
  promoId?: string;
  promoCode?: string;
  categoryId?: string;
  subtotal?: number;
}

/**
 * Validates and atomically increments `used_count` on a promo voucher
 * inside a Firestore transaction so quota cannot be exceeded under concurrency.
 */
export const claimPromo = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Login diperlukan untuk klaim promo.");
  }

  const data = (request.data ?? {}) as ClaimPromoRequest;
  const promoId = typeof data.promoId === "string" ? data.promoId.trim() : "";
  const promoCode =
    typeof data.promoCode === "string" ? data.promoCode.trim().toUpperCase() : "";
  const categoryId =
    typeof data.categoryId === "string" ? data.categoryId.trim() : "";
  const subtotal = typeof data.subtotal === "number" ? data.subtotal : 0;

  if (!promoId && !promoCode) {
    throw new HttpsError("invalid-argument", "promoId atau promoCode wajib diisi.");
  }
  if (!categoryId) {
    throw new HttpsError("invalid-argument", "categoryId wajib diisi.");
  }
  if (subtotal < 0) {
    throw new HttpsError("invalid-argument", "subtotal tidak valid.");
  }

  let targetRef = promoId ? db.collection("promos").doc(promoId) : null;
  if (!targetRef) {
    const querySnap = await db
      .collection("promos")
      .where("code", "==", promoCode)
      .limit(1)
      .get();
    if (querySnap.empty) {
      throw new HttpsError("not-found", "Kode promo tidak ditemukan.");
    }
    targetRef = querySnap.docs[0].ref;
  }

  return db.runTransaction(async (tx) => {
    const snap = await tx.get(targetRef);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Promo tidak ditemukan.");
    }

    const promo = snap.data()!;
    const isActive = promo.is_active === true;
    const quota = Number(promo.quota ?? 0);
    const usedCount = Number(promo.used_count ?? 0);
    const minTransaction = Number(promo.min_transaction ?? 0);
    const applicableCategories = Array.isArray(promo.applicable_categories)
      ? (promo.applicable_categories as string[])
      : ["all"];

    const now = Timestamp.now();
    const validFrom = promo.valid_from as Timestamp | undefined;
    const validUntil = promo.valid_until as Timestamp | undefined;

    if (!isActive) {
      throw new HttpsError("failed-precondition", "Promo sudah tidak aktif.");
    }
    if (validFrom && now.toMillis() < validFrom.toMillis()) {
      throw new HttpsError("failed-precondition", "Promo belum dimulai.");
    }
    if (validUntil && now.toMillis() > validUntil.toMillis()) {
      throw new HttpsError("failed-precondition", "Masa berlaku promo sudah habis.");
    }
    if (usedCount >= quota) {
      throw new HttpsError("resource-exhausted", "Kuota promo sudah habis.");
    }
    if (subtotal < minTransaction) {
      throw new HttpsError(
        "failed-precondition",
        `Minimal transaksi untuk promo ini adalah Rp ${minTransaction}.`
      );
    }
    if (
      !applicableCategories.includes("all") &&
      !applicableCategories.includes(categoryId)
    ) {
      throw new HttpsError(
        "failed-precondition",
        "Promo tidak berlaku untuk kategori layanan ini."
      );
    }

    const discountType = String(promo.discount_type ?? "fixed_amount");
    const discountValue = Number(promo.discount_value ?? 0);
    const maxDiscount =
      promo.max_discount_amount != null
        ? Number(promo.max_discount_amount)
        : null;

    let discountAmount = 0;
    if (discountType === "percentage") {
      const raw = Math.floor((subtotal * discountValue) / 100);
      const capped = maxDiscount != null ? Math.min(raw, maxDiscount) : raw;
      discountAmount = Math.min(capped, subtotal);
    } else {
      discountAmount = Math.min(discountValue, subtotal);
    }

    tx.update(targetRef, {
      used_count: FieldValue.increment(1),
    });

    return {
      promoId: snap.id,
      code: String(promo.code ?? ""),
      title: String(promo.title ?? ""),
      discountAmount,
    };
  });
});
