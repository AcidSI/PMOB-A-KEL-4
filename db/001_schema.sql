-- ============================================================================
-- Find!t — Skema Database Relasional Lengkap (26 Tabel · 34 Relasi)
-- Target DBMS : MySQL 8.0+ / MariaDB 10.11+
-- Charset     : utf8mb4 / utf8mb4_unicode_ci
-- Catatan     : Semua DATETIME disimpan dalam UTC. Tanpa Firebase Database.
-- ============================================================================

CREATE DATABASE IF NOT EXISTS `findit`
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;

USE `findit`;

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS `notifications`;
DROP TABLE IF EXISTS `claim_suspensions`;
DROP TABLE IF EXISTS `claim_comments`;
DROP TABLE IF EXISTS `claims`;
DROP TABLE IF EXISTS `matches`;
DROP TABLE IF EXISTS `report_flags`;
DROP TABLE IF EXISTS `report_reminders`;
DROP TABLE IF EXISTS `report_edits`;
DROP TABLE IF EXISTS `report_photos`;
DROP TABLE IF EXISTS `report_private`;
DROP TABLE IF EXISTS `reports`;
DROP TABLE IF EXISTS `privacy_consents`;
DROP TABLE IF EXISTS `user_sessions`;
DROP TABLE IF EXISTS `login_attempts`;
DROP TABLE IF EXISTS `auth_tokens`;
DROP TABLE IF EXISTS `users`;
DROP TABLE IF EXISTS `app_settings`;
DROP TABLE IF EXISTS `search_synonyms`;
DROP TABLE IF EXISTS `landmark_aliases`;
DROP TABLE IF EXISTS `campus_landmarks`;
DROP TABLE IF EXISTS `color_keywords`;
DROP TABLE IF EXISTS `item_colors`;
DROP TABLE IF EXISTS `category_relations`;
DROP TABLE IF EXISTS `category_keywords`;
DROP TABLE IF EXISTS `categories`;
DROP TABLE IF EXISTS `allowed_email_domains`;

SET FOREIGN_KEY_CHECKS = 1;

-- ============================================================================
-- A. DATA MASTER (7 TABEL + allowed_email_domains + campus_landmarks)
-- ============================================================================

-- 1. allowed_email_domains
CREATE TABLE `allowed_email_domains` (
  `domain`     VARCHAR(100) NOT NULL,
  `role`       ENUM('student', 'staff') NOT NULL,
  `is_active`  BOOLEAN NOT NULL DEFAULT 1,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`domain`),
  UNIQUE KEY `uk_allowed_email_domain_role` (`domain`, `role`)
) ENGINE=InnoDB;

-- 2. categories
CREATE TABLE `categories` (
  `id`           VARCHAR(40) NOT NULL,
  `name`         VARCHAR(60) NOT NULL,
  `examples`     VARCHAR(150) NOT NULL DEFAULT '',
  `is_sensitive` BOOLEAN NOT NULL DEFAULT 0,
  `is_fallback`  BOOLEAN NOT NULL DEFAULT 0,
  `sort_order`   SMALLINT NOT NULL DEFAULT 0,
  `is_active`    BOOLEAN NOT NULL DEFAULT 1,
  `created_at`   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_categories_name` (`name`)
) ENGINE=InnoDB;

-- 3. category_keywords (FK #1)
CREATE TABLE `category_keywords` (
  `category_id` VARCHAR(40) NOT NULL,
  `keyword`     VARCHAR(40) NOT NULL,
  PRIMARY KEY (`category_id`, `keyword`),
  CONSTRAINT `fk_category_keywords_category`
    FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 4. category_relations (FK #2, #3)
CREATE TABLE `category_relations` (
  `category_a` VARCHAR(40) NOT NULL,
  `category_b` VARCHAR(40) NOT NULL,
  `multiplier` DECIMAL(3,2) NOT NULL DEFAULT 1.00,
  PRIMARY KEY (`category_a`, `category_b`),
  CONSTRAINT `fk_category_relations_a`
    FOREIGN KEY (`category_a`) REFERENCES `categories` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_category_relations_b`
    FOREIGN KEY (`category_b`) REFERENCES `categories` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 5. item_colors
CREATE TABLE `item_colors` (
  `id`          VARCHAR(20) NOT NULL,
  `name`        VARCHAR(30) NOT NULL,
  `swatch_argb` INT NOT NULL,
  `sort_order`  SMALLINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_item_colors_name` (`name`)
) ENGINE=InnoDB;

-- 6. color_keywords (FK #4)
CREATE TABLE `color_keywords` (
  `color_id` VARCHAR(20) NOT NULL,
  `keyword`  VARCHAR(30) NOT NULL,
  PRIMARY KEY (`color_id`, `keyword`),
  CONSTRAINT `fk_color_keywords_color`
    FOREIGN KEY (`color_id`) REFERENCES `item_colors` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 7. campus_landmarks
CREATE TABLE `campus_landmarks` (
  `id`         SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `name`       VARCHAR(80) NOT NULL,
  `latitude`   DECIMAL(9,6) NOT NULL,
  `longitude`  DECIMAL(9,6) NOT NULL,
  `is_active`  BOOLEAN NOT NULL DEFAULT 1,
  `sort_order` SMALLINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_campus_landmarks_name` (`name`)
) ENGINE=InnoDB;

-- 8. landmark_aliases (FK #5)
CREATE TABLE `landmark_aliases` (
  `landmark_id` SMALLINT UNSIGNED NOT NULL,
  `alias`       VARCHAR(40) NOT NULL,
  `priority`    SMALLINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`alias`),
  KEY `idx_landmark_aliases_landmark` (`landmark_id`),
  CONSTRAINT `fk_landmark_aliases_landmark`
    FOREIGN KEY (`landmark_id`) REFERENCES `campus_landmarks` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 9. search_synonyms
CREATE TABLE `search_synonyms` (
  `word`     VARCHAR(30) NOT NULL,
  `group_no` SMALLINT NOT NULL,
  PRIMARY KEY (`word`),
  KEY `idx_search_synonyms_group` (`group_no`)
) ENGINE=InnoDB;

-- 10. app_settings
CREATE TABLE `app_settings` (
  `setting_key`   VARCHAR(60) NOT NULL,
  `setting_value` VARCHAR(255) NOT NULL,
  `description`   VARCHAR(255) NOT NULL DEFAULT '',
  `updated_at`    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`setting_key`)
) ENGINE=InnoDB;

-- ============================================================================
-- B. MODUL AUTH & PROFIL (5 TABEL + allowed_email_domains)
-- ============================================================================

-- 11. users (FK #6)
CREATE TABLE `users` (
  `id`                   CHAR(36) NOT NULL,
  `email`                VARCHAR(254) NOT NULL,
  `email_domain`         VARCHAR(100) NOT NULL,
  `role`                 ENUM('student', 'staff') NOT NULL,
  `campus_id`            VARCHAR(18) NULL,
  `full_name`            VARCHAR(50) NOT NULL,
  `avatar_url`           VARCHAR(500) NULL,
  `password_hash`        VARCHAR(255) NOT NULL,
  `login_enabled`        BOOLEAN NOT NULL DEFAULT 1,
  `email_verified_at`    DATETIME NULL,
  `match_alerts_enabled` BOOLEAN NOT NULL DEFAULT 1,
  `password_changed_at`  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `last_login_at`        DATETIME NULL,
  `created_at`           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `deleted_at`           DATETIME NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_users_email` (`email`),
  UNIQUE KEY `uk_users_campus_id` (`campus_id`),
  KEY `idx_users_domain_role` (`email_domain`, `role`),
  CONSTRAINT `fk_users_allowed_domain`
    FOREIGN KEY (`email_domain`, `role`)
    REFERENCES `allowed_email_domains` (`domain`, `role`)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 12. auth_tokens (FK #7)
CREATE TABLE `auth_tokens` (
  `id`         CHAR(36) NOT NULL,
  `user_id`    CHAR(36) NOT NULL,
  `purpose`    ENUM('verify_email', 'reset_password') NOT NULL,
  `token_hash` CHAR(64) NOT NULL,
  `expires_at` DATETIME NOT NULL,
  `used_at`    DATETIME NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_auth_tokens_hash` (`token_hash`),
  KEY `idx_auth_tokens_user_purpose` (`user_id`, `purpose`),
  CONSTRAINT `fk_auth_tokens_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 13. login_attempts (FK #8)
CREATE TABLE `login_attempts` (
  `id`           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `identity_key` VARCHAR(254) NOT NULL,
  `user_id`      CHAR(36) NULL,
  `succeeded`    BOOLEAN NOT NULL,
  `ip_address`   VARCHAR(45) NULL,
  `user_agent`   VARCHAR(255) NULL,
  `created_at`   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_login_attempts_identity_time` (`identity_key`, `created_at`),
  KEY `idx_login_attempts_user` (`user_id`),
  CONSTRAINT `fk_login_attempts_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 14. user_sessions (FK #9)
CREATE TABLE `user_sessions` (
  `id`                  CHAR(36) NOT NULL,
  `user_id`             CHAR(36) NOT NULL,
  `refresh_token_hash`  CHAR(64) NOT NULL,
  `device_name`         VARCHAR(100) NULL,
  `fcm_installation_id` VARCHAR(255) NULL,
  `fcm_updated_at`      DATETIME NULL,
  `ip_address`          VARCHAR(45) NULL,
  `created_at`          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `last_used_at`        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `expires_at`          DATETIME NOT NULL,
  `revoked_at`          DATETIME NULL,
  `fid_active`          VARCHAR(255) GENERATED ALWAYS AS (
    IF(`revoked_at` IS NULL, `fcm_installation_id`, NULL)
  ) VIRTUAL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_sessions_refresh_token` (`refresh_token_hash`),
  UNIQUE KEY `uk_user_sessions_fid_active` (`fid_active`),
  KEY `idx_user_sessions_user` (`user_id`),
  CONSTRAINT `fk_user_sessions_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 15. privacy_consents (FK #10)
CREATE TABLE `privacy_consents` (
  `id`             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`        CHAR(36) NOT NULL,
  `policy_version` VARCHAR(20) NOT NULL,
  `consented_at`   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `ip_address`     VARCHAR(45) NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_privacy_consents_user_version` (`user_id`, `policy_version`),
  CONSTRAINT `fk_privacy_consents_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- ============================================================================
-- C. MODUL 1 & 2: REPORTING, LOCATION & MODERASI (6 TABEL)
-- ============================================================================

-- 16. reports (FK #11, #12, #13, #14, #15, #16)
CREATE TABLE `reports` (
  `id`                      VARCHAR(64) NOT NULL,
  `type`                    ENUM('lost', 'found') NOT NULL,
  `origin`                  ENUM('form', 'direct_claim', 'quick_found') NOT NULL DEFAULT 'form',
  `source_report_id`        VARCHAR(64) NULL,
  `owner_id`                CHAR(36) NOT NULL,
  `reporter_label`          VARCHAR(50) NULL,
  `name`                    VARCHAR(60) NOT NULL,
  `description`             VARCHAR(300) NOT NULL,
  `category_id`             VARCHAR(40) NOT NULL,
  `legacy_category2_id`     VARCHAR(40) NULL,
  `color_id`                VARCHAR(20) NULL,
  `legacy_color_text`       VARCHAR(30) NULL,
  `brand`                   VARCHAR(30) NULL,
  `location_text`           VARCHAR(80) NOT NULL,
  `landmark_id`             SMALLINT UNSIGNED NULL,
  `latitude`                DECIMAL(9,6) NULL,
  `longitude`               DECIMAL(9,6) NULL,
  `is_location_approximate` BOOLEAN NOT NULL DEFAULT 0,
  `event_start`             DATETIME NOT NULL,
  `event_end`               DATETIME NULL,
  `keeping`                 ENUM('with_finder', 'at_security_post') NULL,
  `keeping_note`            VARCHAR(80) NULL,
  `photo_taken_at`          DATETIME NULL,
  `photo_lat`               DECIMAL(9,6) NULL,
  `photo_lng`               DECIMAL(9,6) NULL,
  `has_unverified_photo`    BOOLEAN NOT NULL DEFAULT 0,
  `icon_category`           VARCHAR(20) NULL,
  `asset_path`              VARCHAR(100) NULL,
  `status`                  ENUM('active', 'in_verification', 'resolved', 'expired', 'removed') NOT NULL DEFAULT 'active',
  `status_before_removed`   ENUM('active', 'in_verification', 'resolved', 'expired') NULL,
  `removed_by`              ENUM('owner', 'auto_flag', 'admin') NULL,
  `removed_at`              DATETIME NULL,
  `closed_reason`           VARCHAR(200) NULL,
  `resolved_at`             DATETIME NULL,
  `created_at`              DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`              DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `expires_at`              DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_reports_id_type` (`id`, `type`),
  KEY `idx_reports_owner` (`owner_id`),
  KEY `idx_reports_type_status` (`type`, `status`),
  KEY `idx_reports_category` (`category_id`),
  KEY `idx_reports_expires` (`expires_at`),
  KEY `idx_reports_coords` (`latitude`, `longitude`),
  CONSTRAINT `fk_reports_source_report`
    FOREIGN KEY (`source_report_id`) REFERENCES `reports` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_reports_owner`
    FOREIGN KEY (`owner_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_reports_category`
    FOREIGN KEY (`category_id`) REFERENCES `categories` (`id`)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_reports_legacy_category2`
    FOREIGN KEY (`legacy_category2_id`) REFERENCES `categories` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_reports_color`
    FOREIGN KEY (`color_id`) REFERENCES `item_colors` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_reports_landmark`
    FOREIGN KEY (`landmark_id`) REFERENCES `campus_landmarks` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 17. report_private (FK #17)
CREATE TABLE `report_private` (
  `report_id`          VARCHAR(64) NOT NULL,
  `secret_detail`      VARCHAR(150) NULL,
  `no_secret_declared` BOOLEAN NOT NULL DEFAULT 0,
  `updated_at`         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`report_id`),
  CONSTRAINT `fk_report_private_report`
    FOREIGN KEY (`report_id`) REFERENCES `reports` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 18. report_photos (FK #18)
CREATE TABLE `report_photos` (
  `id`          CHAR(36) NOT NULL,
  `report_id`   VARCHAR(64) NOT NULL,
  `position`    TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `storage_key` VARCHAR(255) NOT NULL,
  `mime_type`   ENUM('image/jpeg', 'image/png', 'image/webp') NOT NULL DEFAULT 'image/jpeg',
  `size_bytes`  INT UNSIGNED NOT NULL,
  `width`       SMALLINT UNSIGNED NULL,
  `height`      SMALLINT UNSIGNED NULL,
  `source`      ENUM('camera', 'gallery') NOT NULL,
  `taken_at`    DATETIME NULL,
  `created_at`  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_report_photos_report_pos` (`report_id`, `position`),
  UNIQUE KEY `uk_report_photos_storage_key` (`storage_key`),
  CONSTRAINT `fk_report_photos_report`
    FOREIGN KEY (`report_id`) REFERENCES `reports` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 19. report_edits (FK #19)
CREATE TABLE `report_edits` (
  `id`        BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `report_id` VARCHAR(64) NOT NULL,
  `edited_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `fields`    JSON NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_report_edits_report` (`report_id`, `edited_at`),
  CONSTRAINT `fk_report_edits_report`
    FOREIGN KEY (`report_id`) REFERENCES `reports` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 20. report_reminders (FK #20)
CREATE TABLE `report_reminders` (
  `report_id`     VARCHAR(64) NOT NULL,
  `kind`          ENUM('expiring', 'expired') NOT NULL,
  `expires_stamp` DATETIME NOT NULL,
  `sent_at`       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `push_sent`     BOOLEAN NOT NULL DEFAULT 0,
  PRIMARY KEY (`report_id`, `kind`, `expires_stamp`),
  CONSTRAINT `fk_report_reminders_report`
    FOREIGN KEY (`report_id`) REFERENCES `reports` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 21. report_flags (FK #21, #22)
CREATE TABLE `report_flags` (
  `id`               CHAR(36) NOT NULL,
  `report_id`        VARCHAR(64) NOT NULL,
  `claim_id`         CHAR(36) NULL,
  `reporter_id`      CHAR(36) NOT NULL,
  `reported_user_id` CHAR(36) NULL,
  `reason`           ENUM('extortion', 'harassment', 'spam', 'fake', 'offensive', 'duplicate', 'other') NOT NULL,
  `note`             VARCHAR(300) NULL,
  `status`           ENUM('open', 'reviewed', 'dismissed', 'actioned') NOT NULL DEFAULT 'open',
  `created_at`       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_report_flags_report_reporter` (`report_id`, `reporter_id`, `reason`),
  KEY `idx_report_flags_reporter` (`reporter_id`),
  KEY `idx_report_flags_status` (`status`),
  CONSTRAINT `fk_report_flags_report`
    FOREIGN KEY (`report_id`) REFERENCES `reports` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_report_flags_reporter`
    FOREIGN KEY (`reporter_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- ============================================================================
-- D. MODUL 3: MATCHING, CLAIM & NOTIFICATIONS (5 TABEL)
-- ============================================================================

-- 22. matches (FK #23, #24)
CREATE TABLE `matches` (
  `id`                  CHAR(36) NOT NULL,
  `lost_report_id`      VARCHAR(64) NOT NULL,
  `lost_type`           ENUM('lost', 'found') NOT NULL DEFAULT 'lost',
  `found_report_id`     VARCHAR(64) NOT NULL,
  `found_type`          ENUM('lost', 'found') NOT NULL DEFAULT 'found',
  `text_score`          DECIMAL(5,2) NOT NULL DEFAULT 0.00,
  `location_score`      DECIMAL(5,2) NOT NULL DEFAULT 0.00,
  `time_score`          DECIMAL(5,2) NOT NULL DEFAULT 0.00,
  `category_multiplier` DECIMAL(3,2) NOT NULL DEFAULT 1.00,
  `score`               DECIMAL(5,2) NOT NULL DEFAULT 0.00,
  `status`              ENUM('suggested', 'viewed', 'dismissed', 'claimed') NOT NULL DEFAULT 'suggested',
  `algorithm_version`   VARCHAR(20) NOT NULL DEFAULT 'v1',
  `created_at`          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_matches_lost_found` (`lost_report_id`, `found_report_id`),
  KEY `idx_matches_found` (`found_report_id`, `found_type`),
  KEY `idx_matches_status_score` (`status`, `score`),
  CONSTRAINT `chk_matches_types` CHECK (`lost_type` = 'lost' AND `found_type` = 'found'),
  CONSTRAINT `fk_matches_lost_report`
    FOREIGN KEY (`lost_report_id`, `lost_type`) REFERENCES `reports` (`id`, `type`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_matches_found_report`
    FOREIGN KEY (`found_report_id`, `found_type`) REFERENCES `reports` (`id`, `type`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 23. claims (FK #25, #26, #27)
CREATE TABLE `claims` (
  `id`                      CHAR(36) NOT NULL,
  `match_id`                CHAR(36) NOT NULL,
  `found_report_id`         VARCHAR(64) NOT NULL,
  `found_type`              ENUM('lost', 'found') NOT NULL DEFAULT 'found',
  `claimant_id`             CHAR(36) NOT NULL,
  `answers`                 VARCHAR(500) NOT NULL DEFAULT '',
  `reason`                  VARCHAR(500) NOT NULL,
  `evidence`                VARCHAR(500) NOT NULL DEFAULT '',
  `status`                  ENUM('pending', 'approved', 'rejected', 'cancelled') NOT NULL DEFAULT 'pending',
  `decided_at`              DATETIME NULL,
  `claimant_confirmed_at`   DATETIME NULL,
  `owner_confirmed_at`      DATETIME NULL,
  `created_at`              DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`              DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `approved_guard`          VARCHAR(64) GENERATED ALWAYS AS (
    IF(`status` = 'approved', `found_report_id`, NULL)
  ) VIRTUAL,
  `open_found_guard`        VARCHAR(105) GENERATED ALWAYS AS (
    IF(`status` IN ('pending', 'approved'), CONCAT(`found_report_id`, ':', `claimant_id`), NULL)
  ) VIRTUAL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_claims_approved_guard` (`approved_guard`),
  UNIQUE KEY `uk_claims_open_found_guard` (`open_found_guard`),
  KEY `idx_claims_match` (`match_id`),
  KEY `idx_claims_found` (`found_report_id`, `found_type`),
  KEY `idx_claims_claimant` (`claimant_id`),
  KEY `idx_claims_status` (`status`),
  CONSTRAINT `chk_claims_found_type` CHECK (`found_type` = 'found'),
  CONSTRAINT `fk_claims_match`
    FOREIGN KEY (`match_id`) REFERENCES `matches` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_claims_found_report`
    FOREIGN KEY (`found_report_id`, `found_type`) REFERENCES `reports` (`id`, `type`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_claims_claimant`
    FOREIGN KEY (`claimant_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 24. claim_comments (FK #28, #29)
CREATE TABLE `claim_comments` (
  `id`         CHAR(36) NOT NULL,
  `claim_id`   CHAR(36) NOT NULL,
  `sender_id`  CHAR(36) NOT NULL,
  `message`    VARCHAR(500) NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_claim_comments_claim_time` (`claim_id`, `created_at`),
  KEY `idx_claim_comments_sender` (`sender_id`),
  CONSTRAINT `fk_claim_comments_claim`
    FOREIGN KEY (`claim_id`) REFERENCES `claims` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_claim_comments_sender`
    FOREIGN KEY (`sender_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 25. claim_suspensions (FK #30)
CREATE TABLE `claim_suspensions` (
  `id`         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `user_id`    CHAR(36) NOT NULL,
  `starts_at`  DATETIME NOT NULL,
  `ends_at`    DATETIME NOT NULL,
  `reason`     VARCHAR(100) NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_claim_suspensions_user_ends` (`user_id`, `ends_at`),
  CONSTRAINT `fk_claim_suspensions_user`
    FOREIGN KEY (`user_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 26. notifications (FK #31, #32, #33, #34)
CREATE TABLE `notifications` (
  `id`           CHAR(36) NOT NULL,
  `recipient_id` CHAR(36) NOT NULL,
  `type`         VARCHAR(40) NOT NULL,
  `title`        VARCHAR(100) NOT NULL,
  `body`         VARCHAR(300) NOT NULL,
  `report_id`    VARCHAR(64) NULL,
  `match_id`     CHAR(36) NULL,
  `claim_id`     CHAR(36) NULL,
  `read_at`      DATETIME NULL,
  `push_sent_at` DATETIME NULL,
  `created_at`   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_notifications_recipient_read` (`recipient_id`, `read_at`, `created_at`),
  KEY `idx_notifications_report` (`report_id`),
  KEY `idx_notifications_match` (`match_id`),
  KEY `idx_notifications_claim` (`claim_id`),
  CONSTRAINT `fk_notifications_recipient`
    FOREIGN KEY (`recipient_id`) REFERENCES `users` (`id`)
    ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `fk_notifications_report`
    FOREIGN KEY (`report_id`) REFERENCES `reports` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_notifications_match`
    FOREIGN KEY (`match_id`) REFERENCES `matches` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_notifications_claim`
    FOREIGN KEY (`claim_id`) REFERENCES `claims` (`id`)
    ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB;

-- ============================================================================
-- E. SEED DATA AWAL (DOMAIN EMAIL UNAND, 10 KATEGORI BAKU, WARNA & LANDMARK)
-- ============================================================================

INSERT INTO `allowed_email_domains` (`domain`, `role`, `is_active`) VALUES
  ('student.unand.ac.id', 'student', 1),
  ('unand.ac.id', 'staff', 1),
  ('fti.unand.ac.id', 'staff', 1),
  ('eng.unand.ac.id', 'staff', 1),
  ('fmipa.unand.ac.id', 'staff', 1),
  ('fekon.unand.ac.id', 'staff', 1),
  ('fk.unand.ac.id', 'staff', 1),
  ('law.unand.ac.id', 'staff', 1);

INSERT INTO `categories` (`id`, `name`, `examples`, `is_sensitive`, `is_fallback`, `sort_order`) VALUES
  ('wallet_card',   'Dompet & Kartu',                'Dompet, KTM, KTP, SIM, ATM',          1, 0, 1),
  ('bag',           'Tas & Ransel',                  'Ransel, totebag, sling bag, pouch',   0, 0, 2),
  ('electronics',   'Elektronik',                    'HP, laptop, earphone, charger, flashdisk', 0, 0, 3),
  ('keys_vehicle',  'Kunci & Kendaraan',             'Kunci motor, kunci kos, STNK, helm',  1, 0, 4),
  ('docs_study',    'Dokumen & Perlengkapan Kuliah', 'Buku, catatan, kalkulator, alat tulis', 0, 0, 5),
  ('apparel',       'Pakaian & Aksesori',            'Jaket, kacamata, jam tangan, topi',   0, 0, 6),
  ('drinkware',     'Botol & Perlengkapan Makan',    'Tumbler, botol minum, kotak makan',   0, 0, 7),
  ('worship',       'Perlengkapan Ibadah',           'Mukena, sajadah, sarung, Al-Quran',   0, 0, 8),
  ('sports',        'Perlengkapan Olahraga',         'Raket, sepatu olahraga, bola',        0, 0, 9),
  ('other',         'Lainnya',                       'Barang lain di luar kategori utama',  0, 1, 10);

INSERT INTO `item_colors` (`id`, `name`, `swatch_argb`, `sort_order`) VALUES
  ('black',  'Hitam',     -14869219, 1),
  ('white',  'Putih',     -1,        2),
  ('grey',   'Abu-abu',   -7829368,  3),
  ('silver', 'Silver',    -4144960,  4),
  ('brown',  'Coklat',    -8825528,  5),
  ('blue',   'Biru',      -14575885, 6),
  ('navy',   'Biru Navy', -14995498, 7),
  ('green',  'Hijau',     -16099020, 8),
  ('red',    'Merah',     -2937041,  9),
  ('yellow', 'Kuning',    -744397,   10),
  ('pink',   'Merah Muda',-1490035,  11),
  ('purple', 'Ungu',      -8570933,  12);

INSERT INTO `campus_landmarks` (`name`, `latitude`, `longitude`, `sort_order`) VALUES
  ('Perpustakaan Pusat',       -0.913350, 100.460420, 1),
  ('Gedung FTI',               -0.914610, 100.459370, 2),
  ('Masjid Nurul Ilmi Unand',  -0.917480, 100.457390, 3),
  ('Auditorium Unand',         -0.915420, 100.458190, 4),
  ('Rektorat Unand',           -0.914870, 100.458890, 5),
  ('Kantin Fakultas Teknik',   -0.915120, 100.461850, 6),
  ('Ruang Kelas GKB 1',        -0.913760, 100.459580, 7),
  ('PKM / Student Center',     -0.916320, 100.458510, 8);

INSERT INTO `app_settings` (`setting_key`, `setting_value`, `description`) VALUES
  ('lost_expiry_days',   '90',  'Masa berlaku laporan kehilangan (hari)'),
  ('found_expiry_days',  '30',  'Masa berlaku laporan temuan (hari)'),
  ('match_threshold',    '60',  'Skor minimum kecocokan untuk notifikasi (%)'),
  ('default_radius_m',   '500', 'Radius default notifikasi lokasi GPS (meter)');
