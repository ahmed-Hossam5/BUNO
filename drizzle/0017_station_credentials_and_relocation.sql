ALTER TYPE "public"."power_bank_movement_type" ADD VALUE 'RELOCATION';
--> statement-breakpoint
CREATE TABLE "station_device_credentials" (
	"station_id" uuid PRIMARY KEY NOT NULL,
	"key_hash" varchar(64) NOT NULL,
	"issued_at" timestamp with time zone DEFAULT now() NOT NULL,
	"revoked_at" timestamp with time zone,
	"last_used_at" timestamp with time zone,
	CONSTRAINT "station_device_credentials_key_hash_unique" UNIQUE("key_hash")
);
--> statement-breakpoint
ALTER TABLE "station_device_credentials" ADD CONSTRAINT "station_device_credentials_station_id_stations_id_fk" FOREIGN KEY ("station_id") REFERENCES "public"."stations"("id") ON DELETE cascade ON UPDATE no action;
