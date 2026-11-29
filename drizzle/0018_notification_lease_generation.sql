ALTER TABLE "notification_deliveries" ADD COLUMN "lease_generation" bigint DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "notification_deliveries" ADD COLUMN "send_attempt_count" integer DEFAULT 0 NOT NULL;--> statement-breakpoint
-- Keep the retry budget already charged by legacy claims. Their actual sends cannot be reconstructed.
UPDATE "notification_deliveries"
SET "lease_generation" = "attempt_count", "send_attempt_count" = "attempt_count"
WHERE "attempt_count" > 0;--> statement-breakpoint
ALTER TABLE "notification_deliveries" ADD CONSTRAINT "notification_deliveries_lease_generation_check" CHECK ("notification_deliveries"."lease_generation" >= 0);--> statement-breakpoint
ALTER TABLE "notification_deliveries" ADD CONSTRAINT "notification_deliveries_send_attempt_count_check" CHECK ("notification_deliveries"."send_attempt_count" >= 0
        AND "notification_deliveries"."send_attempt_count" <= "notification_deliveries"."max_attempts");
