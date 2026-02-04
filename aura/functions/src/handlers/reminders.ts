/**
 * Reminder Handlers
 * 
 * CRUD operations for reminders stored in Firestore.
 * Provides server-side validation and triggers cross-device sync.
 */

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import { v4 as uuidv4 } from "uuid";

const db = admin.firestore();

// Reminder interface matching Kotlin/Swift models
interface Reminder {
  id: string;
  userId: string;
  title: string;
  notes: string | null;
  dueAt: admin.firestore.Timestamp;
  priority: "low" | "normal" | "urgent";
  recurrenceRule: string | null; // RFC 5545 RRULE
  categoryId: string | null;
  tags: string[];
  location: ReminderLocation | null;
  isCompleted: boolean;
  completedAt: admin.firestore.Timestamp | null;
  isArchived: boolean;
  archivedAt: admin.firestore.Timestamp | null;
  isSnoozed: boolean;
  snoozedUntil: admin.firestore.Timestamp | null;
  snoozeCount: number;
  createdAt: admin.firestore.Timestamp;
  updatedAt: admin.firestore.Timestamp;
  createdByDevice: string | null;
  lastModifiedByDevice: string | null;
}

interface ReminderLocation {
  latitude: number;
  longitude: number;
  address: string | null;
  radius: number; // meters
  triggerOnEnter: boolean;
  triggerOnExit: boolean;
}

interface Category {
  id: string;
  name: string;
  color: string;
  icon: string | null;
  sortOrder: number;
  createdAt: admin.firestore.Timestamp;
}

// Limits based on subscription tier
const TIER_LIMITS = {
  free: {
    maxReminders: 50,
    maxCategories: 5,
    allowLocation: false,
    allowRecurrence: false
  },
  pro: {
    maxReminders: 1000,
    maxCategories: 50,
    allowLocation: true,
    allowRecurrence: true
  },
  team: {
    maxReminders: 10000,
    maxCategories: 500,
    allowLocation: true,
    allowRecurrence: true
  }
};

/**
 * Get user's subscription tier limits.
 */
async function getUserLimits(userId: string) {
  const userDoc = await db.collection("users").doc(userId).get();
  const tier = userDoc.data()?.subscription?.tier || "free";
  return TIER_LIMITS[tier as keyof typeof TIER_LIMITS] || TIER_LIMITS.free;
}

/**
 * Create a new reminder.
 */
export const createReminder = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const {
      title,
      notes,
      dueAt,
      priority,
      recurrenceRule,
      categoryId,
      tags,
      location,
      deviceId
    } = data;

    // Validate required fields
    if (!title || typeof title !== "string") {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Title is required"
      );
    }

    if (title.length > 500) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Title must be less than 500 characters"
      );
    }

    if (!dueAt) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Due date is required"
      );
    }

    // Check limits
    const limits = await getUserLimits(userId);

    // Count existing reminders
    const reminderCount = await db
      .collection("users")
      .doc(userId)
      .collection("reminders")
      .where("isArchived", "==", false)
      .count()
      .get();

    if (reminderCount.data().count >= limits.maxReminders) {
      throw new functions.https.HttpsError(
        "resource-exhausted",
        `Reminder limit reached (${limits.maxReminders}). Upgrade to create more.`
      );
    }

    // Check feature access
    if (recurrenceRule && !limits.allowRecurrence) {
      throw new functions.https.HttpsError(
        "permission-denied",
        "Recurring reminders require Pro subscription"
      );
    }

    if (location && !limits.allowLocation) {
      throw new functions.https.HttpsError(
        "permission-denied",
        "Location-based reminders require Pro subscription"
      );
    }

    // Validate priority
    const validPriorities = ["low", "normal", "urgent"];
    if (priority && !validPriorities.includes(priority)) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Invalid priority value"
      );
    }

    // Validate category exists if provided
    if (categoryId) {
      const categoryDoc = await db
        .collection("users")
        .doc(userId)
        .collection("categories")
        .doc(categoryId)
        .get();

      if (!categoryDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "Category not found"
        );
      }
    }

    try {
      const now = admin.firestore.Timestamp.now();
      const reminderId = uuidv4();

      const reminder: Reminder = {
        id: reminderId,
        userId,
        title: title.trim(),
        notes: notes?.trim() || null,
        dueAt: admin.firestore.Timestamp.fromDate(new Date(dueAt)),
        priority: priority || "normal",
        recurrenceRule: recurrenceRule || null,
        categoryId: categoryId || null,
        tags: Array.isArray(tags) ? tags.slice(0, 20) : [],
        location: location || null,
        isCompleted: false,
        completedAt: null,
        isArchived: false,
        archivedAt: null,
        isSnoozed: false,
        snoozedUntil: null,
        snoozeCount: 0,
        createdAt: now,
        updatedAt: now,
        createdByDevice: deviceId || null,
        lastModifiedByDevice: deviceId || null
      };

      await db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .doc(reminderId)
        .set(reminder);

      functions.logger.info("Reminder created", {
        userId,
        reminderId,
        title: reminder.title
      });

      return {
        success: true,
        reminderId,
        reminder: {
          ...reminder,
          dueAt: reminder.dueAt.toDate(),
          createdAt: reminder.createdAt.toDate(),
          updatedAt: reminder.updatedAt.toDate()
        }
      };

    } catch (error) {
      functions.logger.error("Failed to create reminder", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to create reminder"
      );
    }
  }
);

/**
 * Update an existing reminder.
 */
export const updateReminder = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { reminderId, updates, deviceId } = data;

    if (!reminderId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Reminder ID is required"
      );
    }

    if (!updates || typeof updates !== "object") {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Updates object is required"
      );
    }

    try {
      const reminderRef = db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .doc(reminderId);

      const reminderDoc = await reminderRef.get();

      if (!reminderDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "Reminder not found"
        );
      }

      // Build update object with only allowed fields
      const allowedFields = [
        "title",
        "notes",
        "dueAt",
        "priority",
        "recurrenceRule",
        "categoryId",
        "tags",
        "location"
      ];

      const updateData: { [key: string]: any } = {
        updatedAt: admin.firestore.Timestamp.now(),
        lastModifiedByDevice: deviceId || null
      };

      // Check feature access for updates
      const limits = await getUserLimits(userId);

      for (const [key, value] of Object.entries(updates)) {
        if (!allowedFields.includes(key)) continue;

        if (key === "title") {
          if (typeof value !== "string" || value.length > 500) {
            throw new functions.https.HttpsError(
              "invalid-argument",
              "Invalid title"
            );
          }
          updateData.title = (value as string).trim();
        } else if (key === "dueAt" && value) {
          updateData.dueAt = admin.firestore.Timestamp.fromDate(new Date(value as string));
        } else if (key === "priority") {
          if (!["low", "normal", "urgent"].includes(value as string)) {
            throw new functions.https.HttpsError(
              "invalid-argument",
              "Invalid priority"
            );
          }
          updateData.priority = value;
        } else if (key === "recurrenceRule") {
          if (value && !limits.allowRecurrence) {
            throw new functions.https.HttpsError(
              "permission-denied",
              "Recurring reminders require Pro subscription"
            );
          }
          updateData.recurrenceRule = value || null;
        } else if (key === "location") {
          if (value && !limits.allowLocation) {
            throw new functions.https.HttpsError(
              "permission-denied",
              "Location reminders require Pro subscription"
            );
          }
          updateData.location = value || null;
        } else if (key === "tags") {
          updateData.tags = Array.isArray(value) ? (value as string[]).slice(0, 20) : [];
        } else {
          updateData[key] = value;
        }
      }

      await reminderRef.update(updateData);

      functions.logger.info("Reminder updated", { userId, reminderId });

      return { success: true, reminderId };

    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      functions.logger.error("Failed to update reminder", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to update reminder"
      );
    }
  }
);

/**
 * Complete a reminder.
 */
export const completeReminder = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { reminderId, deviceId } = data;

    if (!reminderId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Reminder ID is required"
      );
    }

    try {
      const reminderRef = db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .doc(reminderId);

      const reminderDoc = await reminderRef.get();

      if (!reminderDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "Reminder not found"
        );
      }

      const reminder = reminderDoc.data() as Reminder;
      const now = admin.firestore.Timestamp.now();

      // Handle recurring reminders
      if (reminder.recurrenceRule) {
        // TODO: Calculate next occurrence and create new reminder
        // For now, just mark as completed
        await reminderRef.update({
          isCompleted: true,
          completedAt: now,
          updatedAt: now,
          lastModifiedByDevice: deviceId || null
        });
      } else {
        await reminderRef.update({
          isCompleted: true,
          completedAt: now,
          updatedAt: now,
          lastModifiedByDevice: deviceId || null
        });
      }

      functions.logger.info("Reminder completed", { userId, reminderId });

      return { success: true, reminderId };

    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      functions.logger.error("Failed to complete reminder", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to complete reminder"
      );
    }
  }
);

/**
 * Snooze a reminder using Sam Beckman Snooze (custom duration).
 */
export const snoozeReminder = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { reminderId, durationMinutes, customInput, deviceId } = data;

    if (!reminderId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Reminder ID is required"
      );
    }

    // Parse Sam Beckman Snooze input if provided
    let snoozeMinutes = durationMinutes || 15;
    
    if (customInput && typeof customInput === "string") {
      const parsed = parseSamBeckmanSnooze(customInput);
      if (parsed !== null) {
        snoozeMinutes = parsed;
      }
    }

    // Limit snooze duration (max 7 days)
    const maxSnoozeMinutes = 7 * 24 * 60;
    if (snoozeMinutes > maxSnoozeMinutes) {
      snoozeMinutes = maxSnoozeMinutes;
    }

    try {
      const reminderRef = db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .doc(reminderId);

      const reminderDoc = await reminderRef.get();

      if (!reminderDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "Reminder not found"
        );
      }

      const reminder = reminderDoc.data() as Reminder;
      const now = new Date();
      const snoozedUntil = new Date(now.getTime() + snoozeMinutes * 60000);

      await reminderRef.update({
        isSnoozed: true,
        snoozedUntil: admin.firestore.Timestamp.fromDate(snoozedUntil),
        snoozeCount: reminder.snoozeCount + 1,
        dueAt: admin.firestore.Timestamp.fromDate(snoozedUntil),
        updatedAt: admin.firestore.Timestamp.now(),
        lastModifiedByDevice: deviceId || null
      });

      functions.logger.info("Reminder snoozed", {
        userId,
        reminderId,
        snoozeMinutes,
        snoozedUntil
      });

      return {
        success: true,
        reminderId,
        snoozedUntil: snoozedUntil.toISOString(),
        snoozeMinutes
      };

    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      functions.logger.error("Failed to snooze reminder", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to snooze reminder"
      );
    }
  }
);

/**
 * Parse Sam Beckman Snooze input (e.g., "2h", "30m", "1d", "2 hours").
 */
function parseSamBeckmanSnooze(input: string): number | null {
  const trimmed = input.trim().toLowerCase();
  
  // Match patterns like "30", "30m", "30 min", "2h", "2 hours", "1d", "1 day"
  const patterns = [
    { regex: /^(\d+)\s*d(?:ay)?s?$/i, multiplier: 24 * 60 },
    { regex: /^(\d+)\s*h(?:(?:ou)?rs?)?$/i, multiplier: 60 },
    { regex: /^(\d+)\s*m(?:in(?:ute)?s?)?$/i, multiplier: 1 },
    { regex: /^(\d+)$/i, multiplier: 1 } // Plain number = minutes
  ];

  for (const { regex, multiplier } of patterns) {
    const match = trimmed.match(regex);
    if (match) {
      const value = parseInt(match[1], 10);
      if (!isNaN(value) && value > 0) {
        return value * multiplier;
      }
    }
  }

  return null;
}

/**
 * Delete a reminder.
 */
export const deleteReminder = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { reminderId, permanent } = data;

    if (!reminderId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Reminder ID is required"
      );
    }

    try {
      const reminderRef = db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .doc(reminderId);

      const reminderDoc = await reminderRef.get();

      if (!reminderDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "Reminder not found"
        );
      }

      if (permanent) {
        // Permanent delete
        await reminderRef.delete();
        functions.logger.info("Reminder permanently deleted", {
          userId,
          reminderId
        });
      } else {
        // Soft delete (archive)
        await reminderRef.update({
          isArchived: true,
          archivedAt: admin.firestore.Timestamp.now(),
          updatedAt: admin.firestore.Timestamp.now()
        });
        functions.logger.info("Reminder archived", { userId, reminderId });
      }

      return { success: true, reminderId, permanent };

    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      functions.logger.error("Failed to delete reminder", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to delete reminder"
      );
    }
  }
);

/**
 * Get all reminders for the current user.
 */
export const getReminders = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { includeCompleted, includeArchived, categoryId, limit, startAfter } = data;

    try {
      let query = db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .orderBy("dueAt", "asc");

      // Filter by archived status
      if (!includeArchived) {
        query = query.where("isArchived", "==", false);
      }

      // Filter by completed status
      if (!includeCompleted) {
        query = query.where("isCompleted", "==", false);
      }

      // Filter by category
      if (categoryId) {
        query = query.where("categoryId", "==", categoryId);
      }

      // Pagination
      if (limit) {
        query = query.limit(Math.min(limit, 100));
      } else {
        query = query.limit(50);
      }

      if (startAfter) {
        const startDoc = await db
          .collection("users")
          .doc(userId)
          .collection("reminders")
          .doc(startAfter)
          .get();
        
        if (startDoc.exists) {
          query = query.startAfter(startDoc);
        }
      }

      const snapshot = await query.get();

      const reminders = snapshot.docs.map((doc) => {
        const data = doc.data() as Reminder;
        return {
          ...data,
          dueAt: data.dueAt?.toDate(),
          createdAt: data.createdAt?.toDate(),
          updatedAt: data.updatedAt?.toDate(),
          completedAt: data.completedAt?.toDate(),
          archivedAt: data.archivedAt?.toDate(),
          snoozedUntil: data.snoozedUntil?.toDate()
        };
      });

      return {
        success: true,
        reminders,
        count: reminders.length,
        hasMore: reminders.length === (limit || 50)
      };

    } catch (error) {
      functions.logger.error("Failed to get reminders", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to get reminders"
      );
    }
  }
);

/**
 * Get a single reminder by ID.
 */
export const getReminder = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { reminderId } = data;

    if (!reminderId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Reminder ID is required"
      );
    }

    try {
      const reminderDoc = await db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .doc(reminderId)
        .get();

      if (!reminderDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "Reminder not found"
        );
      }

      const data = reminderDoc.data() as Reminder;

      return {
        success: true,
        reminder: {
          ...data,
          dueAt: data.dueAt?.toDate(),
          createdAt: data.createdAt?.toDate(),
          updatedAt: data.updatedAt?.toDate(),
          completedAt: data.completedAt?.toDate(),
          archivedAt: data.archivedAt?.toDate(),
          snoozedUntil: data.snoozedUntil?.toDate()
        }
      };

    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      functions.logger.error("Failed to get reminder", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to get reminder"
      );
    }
  }
);

// ===== Category Management =====

/**
 * Create a category.
 */
export const createCategory = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { name, color, icon } = data;

    if (!name || typeof name !== "string") {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Category name is required"
      );
    }

    // Check limits
    const limits = await getUserLimits(userId);
    const categoryCount = await db
      .collection("users")
      .doc(userId)
      .collection("categories")
      .count()
      .get();

    if (categoryCount.data().count >= limits.maxCategories) {
      throw new functions.https.HttpsError(
        "resource-exhausted",
        `Category limit reached (${limits.maxCategories}). Upgrade to create more.`
      );
    }

    try {
      const categoryId = uuidv4();
      const now = admin.firestore.Timestamp.now();

      const category: Category = {
        id: categoryId,
        name: name.trim(),
        color: color || "#007AFF",
        icon: icon || null,
        sortOrder: categoryCount.data().count,
        createdAt: now
      };

      await db
        .collection("users")
        .doc(userId)
        .collection("categories")
        .doc(categoryId)
        .set(category);

      functions.logger.info("Category created", { userId, categoryId, name });

      return {
        success: true,
        categoryId,
        category
      };

    } catch (error) {
      functions.logger.error("Failed to create category", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to create category"
      );
    }
  }
);

/**
 * Get all categories.
 */
export const getCategories = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;

    try {
      const snapshot = await db
        .collection("users")
        .doc(userId)
        .collection("categories")
        .orderBy("sortOrder", "asc")
        .get();

      const categories = snapshot.docs.map((doc) => doc.data());

      return { success: true, categories };

    } catch (error) {
      functions.logger.error("Failed to get categories", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to get categories"
      );
    }
  }
);

/**
 * Delete a category.
 */
export const deleteCategory = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { categoryId } = data;

    if (!categoryId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Category ID is required"
      );
    }

    try {
      // Remove category from all reminders that use it
      const remindersWithCategory = await db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .where("categoryId", "==", categoryId)
        .get();

      const batch = db.batch();
      remindersWithCategory.docs.forEach((doc) => {
        batch.update(doc.ref, { categoryId: null });
      });

      // Delete the category
      const categoryRef = db
        .collection("users")
        .doc(userId)
        .collection("categories")
        .doc(categoryId);

      batch.delete(categoryRef);
      await batch.commit();

      functions.logger.info("Category deleted", { userId, categoryId });

      return { success: true, categoryId };

    } catch (error) {
      functions.logger.error("Failed to delete category", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to delete category"
      );
    }
  }
);